$ErrorActionPreference = "Stop"

$projectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$outputDirectory = Join-Path $projectRoot "infrastructure/environments/dev/build/telemetry"
New-Item -ItemType Directory -Force -Path $outputDirectory | Out-Null

# Lambda's provided.al2023 runtime needs a Linux executable named "bootstrap".
$env:GOOS = "linux"
$env:GOARCH = "amd64"
$env:CGO_ENABLED = "0"
Push-Location $PSScriptRoot
try {
    go build -trimpath -o (Join-Path $outputDirectory "bootstrap") .
    if ($LASTEXITCODE -ne 0) {
        throw "Go build failed with exit code $LASTEXITCODE"
    }
}
finally {
    Pop-Location
    Remove-Item Env:GOOS, Env:GOARCH, Env:CGO_ENABLED -ErrorAction SilentlyContinue
}

Write-Host "Built Lambda bootstrap at $outputDirectory"
