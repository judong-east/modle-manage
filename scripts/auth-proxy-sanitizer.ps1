param(
  [Parameter(Mandatory=$true)][string]$AuthDir,
  [Parameter(Mandatory=$true)][string]$BackupDir,
  [switch]$Once
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Read-AuthDocument {
  param([Parameter(Mandatory=$true)][string]$Path)

  for ($attempt = 0; $attempt -lt 6; $attempt++) {
    try {
      $raw = [IO.File]::ReadAllText($Path)
      if (-not $raw.Trim()) { return $null }
      return $raw | ConvertFrom-Json
    } catch [IO.IOException] {
      Start-Sleep -Milliseconds 150
    } catch {
      return $null
    }
  }
  return $null
}

function Remove-XaiProxyOverride {
  param([Parameter(Mandatory=$true)][string]$Path)

  $document = Read-AuthDocument -Path $Path
  if ($null -eq $document) { return $false }

  $propertyNames = @($document.PSObject.Properties.Name)
  if (-not ($propertyNames -contains 'type') -or [string]$document.type -ne 'xai') { return $false }
  if (-not ($propertyNames -contains 'proxy_url')) { return $false }

  New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null
  $stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
  $backupName = '{0}-{1}-{2}' -f $stamp,([guid]::NewGuid().ToString('N').Substring(0,8)),(Split-Path -Leaf $Path)
  Copy-Item -LiteralPath $Path -Destination (Join-Path $BackupDir $backupName)

  $document.PSObject.Properties.Remove('proxy_url')
  $json = $document | ConvertTo-Json -Depth 100
  $tempPath = '{0}.sanitizing-{1}.tmp' -f $Path,$PID
  try {
    [IO.File]::WriteAllText($tempPath,$json,(New-Object Text.UTF8Encoding($false)))
    Move-Item -LiteralPath $tempPath -Destination $Path -Force
  } finally {
    if (Test-Path -LiteralPath $tempPath) {
      Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
    }
  }

  Write-Output ('{0} removed xAI proxy override from {1}' -f (Get-Date -Format 's'),(Split-Path -Leaf $Path))
  return $true
}

function Invoke-AuthScan {
  if (-not (Test-Path -LiteralPath $AuthDir)) { return }
  Get-ChildItem -LiteralPath $AuthDir -Filter '*.json' -File -ErrorAction SilentlyContinue | ForEach-Object {
    try {
      Remove-XaiProxyOverride -Path $_.FullName | Out-Null
    } catch {
      Write-Warning ('Could not sanitize {0}: {1}' -f $_.Name,$_.Exception.Message)
    }
  }
}

New-Item -ItemType Directory -Force -Path $AuthDir,$BackupDir | Out-Null
Invoke-AuthScan
if ($Once) { return }

$watcher = New-Object IO.FileSystemWatcher
$watcher.Path = $AuthDir
$watcher.Filter = '*.json'
$watcher.IncludeSubdirectories = $false
$watcher.NotifyFilter = [IO.NotifyFilters]'FileName, LastWrite, Size'
$watcher.EnableRaisingEvents = $true

Write-Output ('{0} watching {1}' -f (Get-Date -Format 's'),$AuthDir)
$nextFullScan = [datetime]::UtcNow.AddSeconds(30)
try {
  while ($true) {
    $change = $watcher.WaitForChanged([IO.WatcherChangeTypes]::All,1000)
    $fullScanDue = [datetime]::UtcNow -ge $nextFullScan
    if (-not $change.TimedOut -or $fullScanDue) {
      if (-not $change.TimedOut) { Start-Sleep -Milliseconds 200 }
      Invoke-AuthScan
      $nextFullScan = [datetime]::UtcNow.AddSeconds(30)
    }
  }
} finally {
  $watcher.Dispose()
}
