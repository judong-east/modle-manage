param([string]$CpaVersion = '', [string]$CpampVersion = '')
. "$PSScriptRoot\scripts\common.ps1"
Initialize-StackDirs
$wasRunning = @{}
foreach ($name in @('cpa','cpamp')) {
  $pidFile = Join-Path $script:RunDir "$name.pid"
  $wasRunning[$name] = $false
  if (Test-Path -LiteralPath $pidFile) {
    $pidText = Get-Content -LiteralPath $pidFile -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($pidText -and (Get-Process -Id ([int]$pidText) -ErrorAction SilentlyContinue)) { $wasRunning[$name] = $true }
  }
}
if ($wasRunning['cpa'] -or $wasRunning['cpamp']) { Stop-CpaStack }
$installedCpa = Install-CpaRelease -Version $CpaVersion
$installedCpamp = Install-CpampRelease -Version $CpampVersion
Save-StackState -CpaVersion $installedCpa -CpampVersion $installedCpamp
Write-CpaConfig | Out-Null
Write-CpampConfig | Out-Null
if ($wasRunning['cpa'] -or $wasRunning['cpamp']) {
  Start-CpaStack
  Start-Sleep -Seconds 2
  Initialize-CpampSetup
  Test-CpaStackHealth | Format-List
}
Write-Host "Updated CPA to $installedCpa and CPAMP to $installedCpamp."
