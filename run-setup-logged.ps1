$ErrorActionPreference = 'Continue'
$logFile = Join-Path $PSScriptRoot 'setup-full-output.log'
Start-Transcript -Path $logFile -Force

Write-Host "=== Setup started at $(Get-Date) ==="
Write-Host "Working directory: $(Get-Location)"
Write-Host "Script root: $PSScriptRoot"
Write-Host ""

# Check if secrets.ps1 already exists
$configDir = Join-Path $PSScriptRoot 'config'
$secretsFile = Join-Path $configDir 'secrets.ps1'

if (-not (Test-Path -LiteralPath $secretsFile)) {
    Write-Host "Generating new secrets..."
    New-Item -ItemType Directory -Force -Path $configDir | Out-Null

    $bytes = New-Object byte[] 24
    [System.Security.Cryptography.RandomNumberGenerator]::Fill($bytes)
    $hex = -join ($bytes | ForEach-Object { $_.ToString('x2') })
    $cpaManagementKey = "mgmt_$hex"

    $bytes2 = New-Object byte[] 24
    [System.Security.Cryptography.RandomNumberGenerator]::Fill($bytes2)
    $hex2 = -join ($bytes2 | ForEach-Object { $_.ToString('x2') })
    $cpaClientApiKey = "api_$hex2"

    $bytes3 = New-Object byte[] 24
    [System.Security.Cryptography.RandomNumberGenerator]::Fill($bytes3)
    $hex3 = -join ($bytes3 | ForEach-Object { $_.ToString('x2') })
    $cpampAdminKey = "cpamp_$hex3"

    @"
`$script:CpaManagementKey = '$cpaManagementKey'
`$script:CpaClientApiKey = '$cpaClientApiKey'
`$script:CpampAdminKey = '$cpampAdminKey'
"@ | Set-Content -LiteralPath $secretsFile -Encoding ascii

    Write-Host "Generated secrets file: $secretsFile"
    Write-Host "  CpaManagementKey: $cpaManagementKey"
    Write-Host "  CpaClientApiKey: $cpaClientApiKey"
    Write-Host "  CpampAdminKey: $cpampAdminKey"
} else {
    Write-Host "Secrets already exist: $secretsFile"
}

Write-Host ""
Write-Host "=== Starting deploy.ps1 ==="

$deployScript = Join-Path $PSScriptRoot 'deploy.ps1'
Write-Host "Deploy script path: $deployScript"
Write-Host "Deploy script exists: $(Test-Path $deployScript)"

try {
    & powershell -NoProfile -ExecutionPolicy Bypass -File $deployScript 2>&1
    Write-Host "deploy.ps1 exit code: $LASTEXITCODE"
} catch {
    Write-Host "deploy.ps1 threw exception: $_"
}

Write-Host ""
Write-Host "=== Setup finished at $(Get-Date) ==="
Write-Host "Checking if secrets.ps1 exists: $(Test-Path $secretsFile)"

Stop-Transcript
