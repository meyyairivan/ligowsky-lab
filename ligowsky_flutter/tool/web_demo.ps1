# Builds the LIGOWSKY web demo and serves it from this PC only. Nothing is uploaded anywhere.
#
#   pwsh tool/web_demo.ps1            build, then serve on http://127.0.0.1:8080 (this PC only)
#   pwsh tool/web_demo.ps1 -Lan       the same, reachable from phones and tablets on the same Wi-Fi
#   pwsh tool/web_demo.ps1 -NoBuild   serve the last build without building again
#
# The demo is `lib/demo_main.dart`: sample rounds in memory, a timer that never opens the microphone, nothing saved.
# Run from ligowsky_flutter/. Needs Flutter 3.50.0 on the PATH and Python 3 (for the local server).
param(
    [switch]$Lan,
    [switch]$NoBuild,
    [int]$Port = 8080
)

$ErrorActionPreference = 'Stop'
$app = Join-Path $PSScriptRoot '..\app' | Resolve-Path
$web = Join-Path $app 'build\web'

if (-not $NoBuild) {
    Push-Location $app
    try {
        # --no-web-resources-cdn: CanvasKit is served from the build's own canvaskit/ folder, not from www.gstatic.com
        flutter build web -t lib/demo_main.dart --release --no-wasm-dry-run --no-web-resources-cdn
        if ($LASTEXITCODE -ne 0) { throw "flutter build web failed ($LASTEXITCODE)" }
    }
    finally { Pop-Location }
}

if (-not (Test-Path (Join-Path $web 'index.html'))) { throw "No build at $web. Run without -NoBuild first." }

$bind = if ($Lan) { '0.0.0.0' } else { '127.0.0.1' }
if ($Lan) {
    $ip = Get-NetIPAddress -AddressFamily IPv4 |
        Where-Object { $_.IPAddress -notlike '169.254*' -and $_.IPAddress -ne '127.0.0.1' -and $_.PrefixOrigin -ne 'WellKnown' } |
        Select-Object -First 1 -ExpandProperty IPAddress
    Write-Host "Open on the phone (same Wi-Fi): http://$($ip):$Port/   (Windows may ask to allow Python through the firewall: allow it on Private networks only)"
}
else {
    Write-Host "Open on this PC: http://127.0.0.1:$Port/"
}
Write-Host 'Stop with Ctrl+C.'

Push-Location $web
try {
    python -m http.server $Port --bind $bind
}
finally { Pop-Location }
