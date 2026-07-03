param(
  [string]$CpaVersion = '',
  [string]$CpampVersion = '',
  [switch]$SkipDownload,
  [switch]$NoStart
)
. "$PSScriptRoot\scripts\common.ps1"
Initialize-StackDirs
Sync-ExistingData
if (-not $SkipDownload) {
  $installedCpa = Install-CpaRelease -Version $CpaVersion
  $installedCpamp = Install-CpampRelease -Version $CpampVersion
  Save-StackState -CpaVersion $installedCpa -CpampVersion $installedCpamp
} elseif (-not (Test-Path -LiteralPath $script:StateFile)) {
  Save-StackState -CpaVersion 'v7.2.49' -CpampVersion 'v1.10.1'
}
Write-CpaConfig | Out-Null
Write-CpampConfig | Out-Null
if (-not $NoStart) {
  Start-CpaStack
  Start-Sleep -Seconds 2
  Initialize-CpampSetup
  Test-CpaStackHealth | Format-List
}
Write-Host 'Deploy complete.'
