$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

Push-Location -LiteralPath $PSScriptRoot
try {
    if (!(Test-Path -LiteralPath '.env') -and !$env:BOOKSTORE_DB) {
        throw 'Configure the MySQL80 connection in lab6/.env. See README.md.'
    }
    $mysql = Get-Service -Name MySQL80 -ErrorAction SilentlyContinue
    if (!$mysql) { throw 'Windows service MySQL80 is missing. See README.md.' }
    if ($mysql.Status -ne 'Running') {
        try { Start-Service -Name MySQL80 -ErrorAction Stop }
        catch { Write-Warning 'MySQL80 could not be started. The gateway will stay online and wait for the Windows service.' }
    }
    if (!(Test-Path -LiteralPath 'frontend/node_modules/.bin/vite.cmd')) {
        npm.cmd --prefix frontend ci --no-audit --no-fund
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    }
    npm.cmd --prefix frontend run build
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    cargo.exe build --locked --manifest-path backend/Cargo.toml
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    $metadata = cargo.exe metadata --locked --no-deps --format-version 1 --manifest-path backend/Cargo.toml
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    $binary = Join-Path ($metadata | ConvertFrom-Json).target_directory 'debug/paper-trail.exe'
    $delay = 1
    while ($true) {
        $started = Get-Date
        & $binary
        $status = $LASTEXITCODE
        if ($status -eq 0 -or $status -eq 2) { exit $status }
        if (((Get-Date) - $started).TotalSeconds -ge 30) { $delay = 1 }
        Write-Warning "Paper Trail exited with code $status. Restarting in $delay second(s)."
        Start-Sleep -Seconds $delay
        $delay = [Math]::Min(15, $delay * 2)
    }
} finally {
    Pop-Location
}
