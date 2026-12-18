param([switch]$Start, [string]$Project = 'secure-ims-hardened')

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    $reports = 'security-reports'
    $beforeDir = Join-Path $reports 'before/hardening'
    $afterDir = Join-Path $reports 'after/hardening'
    New-Item -ItemType Directory -Force $beforeDir, $afterDir | Out-Null
    $compose = @('compose', '-p', $Project, '-f', 'compose.hardened.yml')

    function Save-Evidence($Data, $Path) {
        $Data | ConvertTo-Json -Depth 12 | Set-Content -Encoding utf8 $Path
    }

    function Get-Controls($Config) {
        foreach ($item in $Config.services.PSObject.Properties) {
            $service = $item.Value
            [ordered]@{
                service = $item.Name
                user = $service.user
                read_only = [bool]$service.read_only
                privileged = [bool]$service.privileged
                cap_drop = $service.cap_drop
                security_opt = $service.security_opt
                mem_limit = $service.mem_limit
                memswap_limit = $service.memswap_limit
                cpus = $service.cpus
                pids_limit = $service.pids_limit
                tmpfs = $service.tmpfs
                networks = @($service.networks.PSObject.Properties.Name)
                ports = $service.ports
                secrets = @($service.secrets | Where-Object { $_ } | ForEach-Object { $_.source })
                environment_keys = @($service.environment.PSObject.Properties.Name | Where-Object { $_ })
            }
        }
    }

    $previousMongo = $env:MONGO_URI
    $previousJwt = $env:JWT_SECRET
    try {
        $env:MONGO_URI = 'mongodb://example.invalid/ims'
        $env:JWT_SECRET = 'baseline-config-placeholder-not-for-use'
        $baseline = docker compose -f compose.yml config --format json
        if ($LASTEXITCODE) { throw 'Cannot render baseline Compose configuration.' }
    } finally {
        $env:MONGO_URI = $previousMongo
        $env:JWT_SECRET = $previousJwt
    }
    $baselineControls = @(Get-Controls ($baseline | ConvertFrom-Json))
    # These image users come from the image configuration and cannot be inferred from the Compose user keys.
    foreach ($service in $baselineControls) {
        $service['image_user'] = @{
            frontend = 'non-root in unprivileged Nginx image'
            backend = 'node (UID 1000)'
        }[$service.service]
    }
    Save-Evidence $baselineControls (Join-Path $beforeDir 'compose-controls.json')

    $rendered = docker @compose config --format json
    if ($LASTEXITCODE) { throw 'Cannot render hardened Compose configuration.' }
    $config = $rendered | ConvertFrom-Json
    $controls = @(Get-Controls $config)
    foreach ($service in $controls) {
        $service['internal_networks'] = @($service.networks | Where-Object { $config.networks.$_.internal })
    }
    Save-Evidence $controls (Join-Path $afterDir 'compose-controls.json')
    $frontendPort = $config.services.frontend.ports[0]
    if (@($config.services.frontend.ports).Count -ne 1 -or
        $frontendPort.host_ip -ne '127.0.0.1' -or $frontendPort.target -ne 8080 -or
        $config.services.backend.ports -or $config.services.mongo.ports) {
        throw 'Unexpected published ports in the hardened configuration.'
    }
    $dbNetworks = $config.services.mongo.networks.PSObject.Properties.Name
    if (-not $config.networks.'database-net'.internal -or
        @($dbNetworks).Count -ne 1 -or $dbNetworks -notcontains 'database-net' -or
        $config.services.frontend.networks.'database-net' -or
        $config.services.backend.networks.PSObject.Properties.Name -notcontains 'database-net' -or
        $config.services.backend.networks.PSObject.Properties.Name -notcontains 'frontend-net') {
        throw 'Unexpected network configuration.'
    }
    foreach ($service in $controls) {
        if ($service.privileged -or $service.user -notmatch '^[1-9][0-9]*:[1-9][0-9]*$' -or
            $service.cap_drop -notcontains 'ALL' -or $service.security_opt -notcontains 'no-new-privileges:true' -or
            -not $service.mem_limit -or $service.memswap_limit -ne $service.mem_limit -or
            -not $service.cpus -or -not $service.pids_limit -or -not ($service.tmpfs -match '^/tmp:.*noexec,nosuid,nodev') -or
            ($service.service -ne 'mongo' -and -not $service.read_only)) {
            throw "Missing hardening control for $($service.service)."
        }
    }
    $backend = $controls | Where-Object service -eq 'backend'
    if ($backend.secrets -notcontains 'jwt_secret' -or $backend.secrets -notcontains 'mongo_uri' -or
        $backend.environment_keys -contains 'JWT_SECRET' -or $backend.environment_keys -contains 'MONGO_URI') {
        throw 'Backend must receive credentials via files.'
    }
    Write-Host 'Static Compose checks passed.'

    $engine = docker info --format '{{.ServerVersion}}' 2>&1
    if ($LASTEXITCODE) {
        Save-Evidence @{status = 'blocked'; reason = ($engine -join ' ')} (Join-Path $afterDir 'runtime-status.json')
        throw 'Docker engine access is unavailable. Static evidence was saved.'
    }
    Save-Evidence @{status = 'incomplete'; engine = [string]$engine} (Join-Path $afterDir 'runtime-status.json')
    if ($Start) {
        docker @compose up --build -d --wait --wait-timeout 180
        if ($LASTEXITCODE) { throw 'Hardened stack failed to start.' }
    }

    $runtime = foreach ($service in $controls) {
        $name = $service.service
        $id = docker @compose ps --status running -q $name
        if ($LASTEXITCODE -or -not $id) { throw "The $name container is not running." }
        $inspection = docker inspect $id | ConvertFrom-Json
        if ($LASTEXITCODE) { throw "Cannot inspect $name." }
        $hostConfig = $inspection.HostConfig
        $uid = docker @compose exec -T $name id -u
        if ($LASTEXITCODE) { throw "Cannot check $name user." }
        $proc = docker @compose exec -T $name cat /proc/1/status
        if ($LASTEXITCODE) { throw "Cannot read $name process status." }
        $published = @($inspection.NetworkSettings.Ports.PSObject.Properties |
            ForEach-Object { $_.Value } | Where-Object { $_ })
        $networks = @($inspection.NetworkSettings.Networks.PSObject.Properties.Name)
        $expectedNetworks = @($service.networks | ForEach-Object { $config.networks.$_.name })
        if ($uid -ne ($service.user -split ':')[0] -or
            -not ($proc -match '^CapEff:\s+0+$') -or -not ($proc -match '^NoNewPrivs:\s+1$') -or
            $hostConfig.Privileged -or $hostConfig.ReadonlyRootfs -ne $service.read_only -or
            $hostConfig.Memory -ne [long]$service.mem_limit -or $hostConfig.MemorySwap -ne [long]$service.memswap_limit -or
            $hostConfig.NanoCpus -ne [long]($service.cpus * 1e9) -or $hostConfig.PidsLimit -ne $service.pids_limit -or
            $hostConfig.Tmpfs.'/tmp' -notmatch 'noexec,nosuid,nodev' -or
            (Compare-Object $expectedNetworks $networks)) {
            throw "Runtime security control failed for $name."
        }
        if (($name -eq 'frontend' -and ($published.Count -ne 1 -or $published[0].HostIp -ne '127.0.0.1' -or
                $published[0].HostPort -ne $frontendPort.published)) -or
            ($name -ne 'frontend' -and $published)) { throw "Unexpected runtime ports for $name." }
        $secretMounts = @($inspection.Mounts | Where-Object { $_.Destination -like '/run/secrets/*' })
        if ($secretMounts.Count -ne $service.secrets.Count -or
            ($secretMounts | Where-Object { $_.RW -or $service.secrets -notcontains ($_.Destination -replace '^/run/secrets/', '') }) -or
            ($name -eq 'backend' -and ($inspection.Config.Env -match '^(JWT_SECRET|MONGO_URI)='))) {
            throw "Unexpected runtime secret delivery for $name."
        }
        if ($inspection.State.Health.Status -ne 'healthy') { throw "The $name container is not healthy." }
        [ordered]@{
            service = $name
            image_id = $inspection.Image
            health = $inspection.State.Health.Status
            uid = $uid
            proc_security = @($proc -match '^(CapEff|NoNewPrivs):')
            read_only = $hostConfig.ReadonlyRootfs
            privileged = $hostConfig.Privileged
            memory_bytes = $hostConfig.Memory
            memory_plus_swap_bytes = $hostConfig.MemorySwap
            cpu_nanos = $hostConfig.NanoCpus
            pids_limit = $hostConfig.PidsLimit
            tmpfs = $hostConfig.Tmpfs.'/tmp'
            networks = $networks
            published_ports = $published
            secret_mounts = @($secretMounts | ForEach-Object { $_.Destination })
        }
    }
    $writeResult = docker @compose exec -T backend sh -c 'if touch /app/.hardening-write-check 2>/dev/null; then rm /app/.hardening-write-check; exit 1; fi; file=$(mktemp /tmp/ims-check.XXXXXX) && rm "$file"'
    if ($LASTEXITCODE) { throw 'Backend filesystem write controls failed.' }
    $health = Invoke-RestMethod "http://127.0.0.1:$($frontendPort.published)/api/health" -TimeoutSec 5
    if ($health.status -ne 'ok') { throw 'The proxied API did not return a healthy response.' }
    Save-Evidence @{status = 'passed'; engine = [string]$engine; api_health = $health.status;
        backend_root_write = 'denied'; backend_tmp_write = 'allowed'; containers = @($runtime)} (Join-Path $afterDir 'runtime-status.json')
    Write-Host "Runtime checks passed. Evidence is under $reports."
} finally {
    Pop-Location
}
