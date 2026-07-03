. "$PSScriptRoot\scripts\common.ps1"
Initialize-StackDirs
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$zip = Join-Path $script:BackupsDir "cpa-stack-migrate-$stamp.zip"
$items = @(
  (Join-Path $script:ConfigDir '*'),
  (Join-Path $script:DataDir '*'),
  (Join-Path $script:StackRoot 'README-DEPLOY.md'),
  (Join-Path $script:StackRoot 'deploy.ps1'),
  (Join-Path $script:StackRoot 'update.ps1'),
  (Join-Path $script:StackRoot 'start.ps1'),
  (Join-Path $script:StackRoot 'stop.ps1'),
  (Join-Path $script:StackRoot 'status.ps1'),
  (Join-Path $script:StackRoot 'scripts')
)
Compress-Archive -Path $items -DestinationPath $zip -Force
Write-Host "Backup created: $zip"
