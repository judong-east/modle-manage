<#
.SYNOPSIS
  一键初始化并部署 CPA + CPAMP 服务栈。
.DESCRIPTION
  如果 config/secrets.ps1 不存在，会使用默认值 jd123456 创建三个初始密钥，
  然后调用 deploy.ps1 下载、安装、配置并启动两个服务。
.PARAMETER CpaVersion
  指定 CPA 版本标签（如 v7.2.67），留空则使用 GitHub 最新版本。
.PARAMETER CpampVersion
  指定 CPAMP 版本标签（如 v1.10.5），留空则使用 GitHub 最新版本。
.PARAMETER NoStart
  仅安装和配置，不启动服务。
.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1
.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1 -NoStart
#>
param(
  [string]$CpaVersion = '',
  [string]$CpampVersion = '',
  [switch]$NoStart
)

$ErrorActionPreference = 'Stop'

$scriptRoot = $PSScriptRoot
$configDir = Join-Path $scriptRoot 'config'
$secretsFile = Join-Path $configDir 'secrets.ps1'

if (-not (Test-Path -LiteralPath $secretsFile)) {
  New-Item -ItemType Directory -Force -Path $configDir | Out-Null
  $cpaManagementKey = 'jd123456'
  $cpaClientApiKey = 'jd123456'
  $cpampAdminKey = 'jd123456'
  @"
`$script:CpaManagementKey = '$cpaManagementKey'
`$script:CpaClientApiKey = '$cpaClientApiKey'
`$script:CpampAdminKey = '$cpampAdminKey'
"@ | Set-Content -LiteralPath $secretsFile -Encoding ascii
  Write-Host "Generated secrets: $secretsFile"
} else {
  Write-Host "Secrets already exist: $secretsFile"
}

Write-Host 'Starting deployment...'
$deployArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $scriptRoot 'deploy.ps1'))
if ($CpaVersion) { $deployArgs += @('-CpaVersion', $CpaVersion) }
if ($CpampVersion) { $deployArgs += @('-CpampVersion', $CpampVersion) }
if ($NoStart) { $deployArgs += '-NoStart' }

& powershell @deployArgs
if ($LASTEXITCODE -ne 0) { throw "deploy.ps1 failed (exit code $LASTEXITCODE)" }
Write-Host 'Setup complete.'
