<#
.SYNOPSIS
  重启服务并应用新的管理密钥。
.DESCRIPTION
  停止 CPA 和 CPAMP，清除 CPAMP 旧的管理凭证数据，
  然后重新启动两个服务。
.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File .\restart.ps1
#>
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\scripts\common.ps1"

Write-Host 'Stopping services...'
Stop-CpaStack

Write-Host 'Clearing CPAMP data for re-initialization...'
$cpampDataDir = Join-Path $script:DataDir 'cpamp'
if (Test-Path -LiteralPath $cpampDataDir) {
  Remove-Item -LiteralPath $cpampDataDir -Recurse -Force
  Write-Host "  Removed: $cpampDataDir"
}

Write-Host 'Starting services with new keys...'
Start-CpaStack
Start-Sleep -Seconds 2
Initialize-CpampSetup
Test-CpaStackHealth | Format-List

Write-Host 'Restart complete.'
Write-Host ''
Write-Host 'Management panel: http://127.0.0.1:18317/management.html'
Write-Host 'Admin key:        jd123456'
Write-Host 'CPA API:          http://127.0.0.1:8317'
Write-Host 'CPA management:   jd123456'
Write-Host 'CPA client API:   jd123456'
