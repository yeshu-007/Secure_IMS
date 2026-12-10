$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    $reports = 'security-reports/terraform'
    New-Item -ItemType Directory -Force $reports | Out-Null

    terraform -version | Set-Content -Encoding utf8 "$reports/version.txt"
    terraform -chdir=infrastructure/terraform init -backend=false -input=false -no-color
    $initExit = $LASTEXITCODE
    terraform -chdir=infrastructure/terraform fmt -recursive
    $formatExit = $LASTEXITCODE
    terraform -chdir=infrastructure/terraform validate -no-color
    $textExit = $LASTEXITCODE

    terraform -chdir=infrastructure/terraform validate -json |
        Set-Content -Encoding utf8 "$reports/validation.json"
    $validationExit = $LASTEXITCODE
    terraform -chdir=infrastructure/terraform providers -no-color |
        Set-Content -Encoding utf8 "$reports/providers.txt"
    $providersExit = $LASTEXITCODE

    $validation = Get-Content "$reports/validation.json" -Raw | ConvertFrom-Json
    if ($null -eq $validation.valid -or $null -eq $validation.error_count -or
        $null -eq $validation.warning_count -or $null -eq $validation.diagnostics) {
        throw 'Terraform did not return the expected JSON validation fields.'
    }
    $validation | Select-Object valid, error_count, warning_count, diagnostics
    if ($initExit -or $formatExit -or $textExit -or $validationExit -or $providersExit -or -not $validation.valid) {
        exit 1
    }
} finally {
    Pop-Location
}
