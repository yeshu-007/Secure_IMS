$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
Set-Location (Split-Path -Parent $PSScriptRoot)

function Invoke-Logged {
    param([string]$Name, [scriptblock]$Command)
    $directory = Join-Path 'security-reports/after' $Name
    New-Item -ItemType Directory -Force $directory | Out-Null
    $global:LASTEXITCODE = 0
    try {
        & $Command 2>&1 | ForEach-Object { "$_" } |
            Set-Content -Encoding utf8 (Join-Path $directory 'execution.txt')
        $status = $global:LASTEXITCODE
    } catch {
        "$_" | Add-Content -Encoding utf8 (Join-Path $directory 'execution.txt')
        $status = 1
    }
    "[$Name] exit $status" | Write-Host
    return $status
}

$previousMetrics = $env:SEMGREP_SEND_METRICS
$env:SEMGREP_SEND_METRICS = 'off'
$semgrep = Invoke-Logged semgrep {
    semgrep scan --config p/javascript --config secure-v2/semgrep-rules --strict `
        --exclude node_modules --exclude dist --exclude build --exclude '.*env*' `
        --json-output security-reports/after/semgrep/semgrep-report.json `
        --text-output security-reports/after/semgrep/semgrep-report.txt `
        secure-v2/frontend secure-v2/backend
    if ($LASTEXITCODE -ne 0) { return }
<<<<<<< HEAD
    python scripts/check-semgrep.py security-reports/after/semgrep/semgrep-report.json
=======
    python scripts/check-semgrep.py security-reports/semgrep/semgrep-report.json
>>>>>>> 4f202ea3bf6269ea6c6940dc3abfea6aa4458f4d
}
$env:SEMGREP_SEND_METRICS = $previousMetrics
$terraform = Invoke-Logged terraform { & "$PSScriptRoot/validate-terraform.ps1" }

if ($env:OS -eq 'Windows_NT') {
    $gitExe = (Get-Command git.exe -ErrorAction SilentlyContinue).Source
    $bash = if ($gitExe) { Join-Path (Split-Path (Split-Path $gitExe)) 'bin/bash.exe' }
} else {
    $bash = 'bash'
}
$trufflehog = Invoke-Logged trufflehog {
    docker info --format '{{.ServerVersion}}'
    if ($LASTEXITCODE -ne 0) { return }
    if (-not $bash) { throw 'Git Bash was not found.' }
    & $bash scripts/scan-secrets.sh
}

$project = 'ims-assessment-' + [guid]::NewGuid().ToString('N').Substring(0, 10)
$composeOptions = @('compose', '-p', $project, '-f', 'compose.yml', '-f', 'compose.security.yml')
$previousMongo = $env:MONGO_URI
$previousSecret = $env:JWT_SECRET
$env:MONGO_URI = 'mongodb://assessment-db:27017/ims_assessment'
$env:JWT_SECRET = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
try {
    $docker = Invoke-Logged docker {
        docker @composeOptions config --quiet
        if ($LASTEXITCODE -ne 0) { return }
        'Compose configuration passed.'
        docker @composeOptions up --build -d --wait --wait-timeout 120
        if ($LASTEXITCODE -ne 0) { return }
        docker @composeOptions ps
    }
    $zap = Invoke-Logged zap {
        if ($docker -ne 0) { throw 'The isolated Compose application could not start. See security-reports/after/docker/execution.txt.' }
        $folder = (Resolve-Path security-reports/after/zap).Path
        Copy-Item .github/zap-baseline.conf (Join-Path $folder 'baseline.conf')
        docker run --rm --network "${project}_default" `
            --mount "type=bind,src=$folder,dst=/zap/wrk" ghcr.io/zaproxy/zaproxy:stable `
            zap-baseline.py -t http://frontend:8080 -c baseline.conf -r zap-report.html `
            -J zap-report.json -w zap-report.md -I
    }
    $trivy = Invoke-Logged trivy { python scripts/assess-trivy.py --include-database }
} finally {
    docker @composeOptions down --volumes 2>&1 | Out-Null
    $env:MONGO_URI = $previousMongo
    $env:JWT_SECRET = $previousSecret
}

if ($semgrep -or $terraform -or $trufflehog -or $docker -or $zap -or $trivy) { exit 1 }
