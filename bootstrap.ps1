param(
  [Parameter(Mandatory=$true)]
  [string]$RepoUrl,
  [string]$Branch = 'main',
  [string]$InstallDir = (Join-Path $env:USERPROFILE 'cpa-stack'),
  [string]$CpaVersion = '',
  [string]$CpampVersion = '',
  [string]$AuthSource = '',
  [string]$CpaManagementKey = '',
  [string]$CpaClientApiKey = '',
  [string]$CpampAdminKey = '',
  [switch]$NoStart
)

$ErrorActionPreference = 'Stop'

function New-Token {
  param([Parameter(Mandatory=$true)][string]$Prefix)
  $bytes = New-Object byte[] 24
  [System.Security.Cryptography.RandomNumberGenerator]::Fill($bytes)
  $hex = -join ($bytes | ForEach-Object { $_.ToString('x2') })
  return "$Prefix$hex"
}

function Ensure-Git {
  $git = Get-Command git.exe -ErrorAction SilentlyContinue
  if (-not $git) { throw 'git.exe was not found in PATH. Install Git for Windows first.' }
}

function Sync-Repository {
  Ensure-Git
  if (-not (Test-Path -LiteralPath $InstallDir)) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $InstallDir) | Out-Null
    & git clone --branch $Branch $RepoUrl $InstallDir
    if ($LASTEXITCODE -ne 0) { throw "git clone failed: $RepoUrl" }
    return
  }

  $gitDir = Join-Path $InstallDir '.git'
  if (-not (Test-Path -LiteralPath $gitDir)) {
    $existing = Get-ChildItem -LiteralPath $InstallDir -Force -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($existing) { throw "InstallDir exists but is not a git repo: $InstallDir" }
    & git clone --branch $Branch $RepoUrl $InstallDir
    if ($LASTEXITCODE -ne 0) { throw "git clone failed: $RepoUrl" }
    return
  }

  & git -C $InstallDir fetch origin $Branch
  if ($LASTEXITCODE -ne 0) { throw "git fetch failed in $InstallDir" }
  & git -C $InstallDir checkout $Branch
  if ($LASTEXITCODE -ne 0) { throw "git checkout failed: $Branch" }
  & git -C $InstallDir pull --ff-only origin $Branch
  if ($LASTEXITCODE -ne 0) { throw "git pull failed in $InstallDir" }
}

function Ensure-Secrets {
  $configDir = Join-Path $InstallDir 'config'
  New-Item -ItemType Directory -Force -Path $configDir | Out-Null
  $secretsFile = Join-Path $configDir 'secrets.ps1'
  if (Test-Path -LiteralPath $secretsFile) {
    Write-Host "Secrets already exist: $secretsFile"
    return
  }

  if (-not $CpaManagementKey) { $CpaManagementKey = if ($env:CPA_MANAGEMENT_KEY) { $env:CPA_MANAGEMENT_KEY } else { New-Token 'mgmt_' } }
  if (-not $CpaClientApiKey) { $CpaClientApiKey = if ($env:CPA_CLIENT_API_KEY) { $env:CPA_CLIENT_API_KEY } else { New-Token 'api_' } }
  if (-not $CpampAdminKey) { $CpampAdminKey = if ($env:CPAMP_ADMIN_KEY) { $env:CPAMP_ADMIN_KEY } else { New-Token 'cpamp_' } }

  @"
`$script:CpaManagementKey = '$CpaManagementKey'
`$script:CpaClientApiKey = '$CpaClientApiKey'
`$script:CpampAdminKey = '$CpampAdminKey'
"@ | Set-Content -LiteralPath $secretsFile -Encoding ascii
  Write-Host "Created secrets: $secretsFile"
}

function Import-AuthFiles {
  if (-not $AuthSource) { return }
  if (-not (Test-Path -LiteralPath $AuthSource)) { throw "AuthSource not found: $AuthSource" }
  $target = Join-Path $InstallDir 'data\cpa\auth'
  New-Item -ItemType Directory -Force -Path $target | Out-Null
  Copy-Item -Path (Join-Path $AuthSource '*.codex.cpa.json') -Destination $target -Force
  Write-Host "Imported CPA auth files from: $AuthSource"
}

Sync-Repository
Ensure-Secrets
Import-AuthFiles

$deploy = Join-Path $InstallDir 'deploy.ps1'
if (-not (Test-Path -LiteralPath $deploy)) { throw "deploy.ps1 not found in $InstallDir" }

$deployArgs = @('-NoProfile','-ExecutionPolicy','Bypass','-File',$deploy)
if ($CpaVersion) { $deployArgs += @('-CpaVersion', $CpaVersion) }
if ($CpampVersion) { $deployArgs += @('-CpampVersion', $CpampVersion) }
if ($NoStart) { $deployArgs += '-NoStart' }

& powershell @deployArgs
if ($LASTEXITCODE -ne 0) { throw "deploy.ps1 failed in $InstallDir" }

Write-Host "Bootstrap complete: $InstallDir"
