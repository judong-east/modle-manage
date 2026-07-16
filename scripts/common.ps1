Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$script:StackRoot = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$script:AppsDir = Join-Path $script:StackRoot 'apps'
$script:ConfigDir = Join-Path $script:StackRoot 'config'
$script:DataDir = Join-Path $script:StackRoot 'data'
$script:DownloadsDir = Join-Path $script:StackRoot 'downloads'
$script:LogsDir = Join-Path $script:StackRoot 'logs'
$script:RunDir = Join-Path $script:StackRoot 'run'
$script:BackupsDir = Join-Path $script:StackRoot 'backups'
$script:StateFile = Join-Path $script:ConfigDir 'versions.json'
$script:SecretsFile = Join-Path $script:ConfigDir 'secrets.ps1'

function Initialize-StackDirs {
  New-Item -ItemType Directory -Force -Path $script:AppsDir,$script:ConfigDir,$script:DataDir,$script:DownloadsDir,$script:LogsDir,$script:RunDir,$script:BackupsDir | Out-Null
  New-Item -ItemType Directory -Force -Path (Join-Path $script:DataDir 'cpa\auth'),(Join-Path $script:DataDir 'cpamp'),(Join-Path $script:AppsDir 'cpa'),(Join-Path $script:AppsDir 'cpamp') | Out-Null
}

function Import-StackSecrets {
  if (-not (Test-Path -LiteralPath $script:SecretsFile)) {
    throw "Missing secrets file: $script:SecretsFile"
  }
  . $script:SecretsFile
}

function ConvertTo-YamlDoubleQuotedValue {
  param([Parameter(Mandatory=$true)][string]$Value)

  if ($Value.Contains("`r") -or $Value.Contains("`n")) {
    throw 'YAML configuration values cannot contain line breaks.'
  }

  return $Value.Replace('\', '\\').Replace('"', '\"')
}

function Get-JsonFromUrl {
  param([Parameter(Mandatory=$true)][string]$Url)
  $raw = & curl.exe -L -s $Url
  if (-not $raw) { throw "Empty response from $Url" }
  return $raw | ConvertFrom-Json
}

function Get-GitHubLatestRelease {
  param([Parameter(Mandatory=$true)][string]$Repo)
  Get-JsonFromUrl "https://api.github.com/repos/$Repo/releases/latest"
}

function Resolve-AssetUrl {
  param(
    [Parameter(Mandatory=$true)]$Release,
    [Parameter(Mandatory=$true)][string]$Pattern
  )
  $asset = $Release.assets | Where-Object { $_.name -like $Pattern } | Select-Object -First 1
  if (-not $asset) { throw "Release $($Release.tag_name) has no asset matching $Pattern" }
  return $asset.browser_download_url
}

function Save-StackState {
  param([string]$CpaVersion,[string]$CpampVersion)
  $state = [ordered]@{
    cpaVersion = $CpaVersion
    cpampVersion = $CpampVersion
    updatedAt = (Get-Date).ToString('s')
  }
  $state | ConvertTo-Json | Set-Content -LiteralPath $script:StateFile -Encoding ascii
}

function Get-StackState {
  if (Test-Path -LiteralPath $script:StateFile) {
    return Get-Content -LiteralPath $script:StateFile -Raw | ConvertFrom-Json
  }
  return $null
}

function Download-File {
  param([Parameter(Mandatory=$true)][string]$Url,[Parameter(Mandatory=$true)][string]$OutFile)
  Write-Host "Downloading $Url"
  & curl.exe -L -o $OutFile $Url
  if ($LASTEXITCODE -ne 0) { throw "Download failed: $Url" }
}

function Expand-ZipClean {
  param([Parameter(Mandatory=$true)][string]$Zip,[Parameter(Mandatory=$true)][string]$Destination)
  if (Test-Path -LiteralPath $Destination) {
    Remove-Item -LiteralPath $Destination -Recurse -Force
  }
  New-Item -ItemType Directory -Force -Path $Destination | Out-Null
  Expand-Archive -LiteralPath $Zip -DestinationPath $Destination -Force
}

function Install-CpaRelease {
  param([string]$Version)
  Initialize-StackDirs
  $release = if ($Version) { Get-JsonFromUrl "https://api.github.com/repos/router-for-me/CLIProxyAPI/releases/tags/$Version" } else { Get-GitHubLatestRelease 'router-for-me/CLIProxyAPI' }
  $tag = $release.tag_name
  $plain = $tag.TrimStart('v')
  $url = Resolve-AssetUrl $release "CLIProxyAPI_${plain}_windows_amd64.zip"
  $zip = Join-Path $script:DownloadsDir "CLIProxyAPI_${plain}_windows_amd64.zip"
  Download-File $url $zip
  $dest = Join-Path $script:AppsDir "cpa\$tag"
  Expand-ZipClean $zip $dest
  return $tag
}

function Install-CpampRelease {
  param([string]$Version)
  Initialize-StackDirs
  $release = if ($Version) { Get-JsonFromUrl "https://api.github.com/repos/seakee/CPA-Manager-Plus/releases/tags/$Version" } else { Get-GitHubLatestRelease 'seakee/CPA-Manager-Plus' }
  $tag = $release.tag_name
  $url = Resolve-AssetUrl $release "cpa-manager-plus_${tag}_windows_amd64.zip"
  $zip = Join-Path $script:DownloadsDir "cpa-manager-plus_${tag}_windows_amd64.zip"
  Download-File $url $zip
  $dest = Join-Path $script:AppsDir "cpamp\$tag"
  Expand-ZipClean $zip $dest
  return $tag
}

function Get-CpaExe {
  $state = Get-StackState
  $version = if ($state -and $state.cpaVersion) { $state.cpaVersion } else { 'v7.2.49' }
  $path = Join-Path $script:AppsDir "cpa\$version\cli-proxy-api.exe"
  if (Test-Path -LiteralPath $path) { return $path }
  $legacy = Join-Path $script:StackRoot 'cpa\cli-proxy-api.exe'
  if (Test-Path -LiteralPath $legacy) { return $legacy }
  throw "CPA executable not found. Run deploy.ps1 first."
}

function Get-CpampHome {
  $state = Get-StackState
  $version = if ($state -and $state.cpampVersion) { $state.cpampVersion } else { 'v1.10.1' }
  $base = Join-Path $script:AppsDir "cpamp\$version"
  if (Test-Path -LiteralPath $base) {
    $exe = Get-ChildItem -LiteralPath $base -Recurse -File -Filter 'cpa-manager-plus.exe' | Select-Object -First 1
    if ($exe) { return $exe.DirectoryName }
  }
  $legacy = Join-Path $script:StackRoot 'cpamp\cpa-manager-plus_v1.10.1_windows_amd64'
  if (Test-Path -LiteralPath (Join-Path $legacy 'cpa-manager-plus.exe')) { return $legacy }
  throw "CPAMP executable not found. Run deploy.ps1 first."
}

function Write-CpaConfig {
  Import-StackSecrets
  $authDir = (Join-Path $script:DataDir 'cpa\auth').Replace('\','/')
  $configuredClientApiKeys = Get-Variable -Name CpaClientApiKeys -Scope Script -ErrorAction SilentlyContinue
  $clientApiKeys = if ($configuredClientApiKeys -and @($script:CpaClientApiKeys).Count -gt 0) {
    @($script:CpaClientApiKeys)
  } else {
    @($script:CpaClientApiKey)
  }
  $clientApiKeys = @($clientApiKeys | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
  if ($clientApiKeys.Count -eq 0) {
    throw 'At least one CPA client API key must be configured.'
  }

  $configuredRemoteManagement = Get-Variable -Name CpaAllowRemoteManagement -Scope Script -ErrorAction SilentlyContinue
  $allowRemoteManagement = if ($configuredRemoteManagement) { [bool]$script:CpaAllowRemoteManagement } else { $false }
  $allowRemoteManagementText = $allowRemoteManagement.ToString().ToLowerInvariant()
  $clientApiKeyLines = @($clientApiKeys | ForEach-Object {
    '  - "' + (ConvertTo-YamlDoubleQuotedValue -Value ([string]$_)) + '"'
  }) -join [Environment]::NewLine
  $content = @"
host: "127.0.0.1"
port: 8317
tls:
  enable: false
  cert: ""
  key: ""
remote-management:
  allow-remote: $allowRemoteManagementText
  secret-key: "$script:CpaManagementKey"
  disable-control-panel: false
  panel-github-repository: "https://github.com/router-for-me/Cli-Proxy-API-Management-Center"
auth-dir: "$authDir"
api-keys:
$clientApiKeyLines
debug: false
logging-to-file: true
logs-max-total-size-mb: 200
usage-statistics-enabled: true
redis-usage-queue-retention-seconds: 3600
proxy-url: "http://127.0.0.1:7897"
request-retry: 3
plugins:
  enabled: true
  dir: "plugins"
routing:
  strategy: "round-robin"
  session-affinity: false
quota-exceeded:
  switch-project: true
  switch-preview-model: true
  antigravity-credits: true
codex:
  identity-confuse: false
"@
  $path = Join-Path $script:ConfigDir 'cpa.config.yaml'
  $content | Set-Content -LiteralPath $path -Encoding ascii
  return $path
}

function Write-CpampConfig {
  $cpampHome = Get-CpampHome
  $data = (Join-Path $script:DataDir 'cpamp').Replace('\','/')
  $config = [ordered]@{ httpAddr = '127.0.0.1:18317'; dataDir = $data }
  $path = Join-Path $cpampHome 'config.json'
  $config | ConvertTo-Json | Set-Content -LiteralPath $path -Encoding ascii
  return $path
}

function Sync-ExistingData {
  Initialize-StackDirs
  $legacyCpamp = Join-Path $script:StackRoot 'cpamp-data'
  $targetCpamp = Join-Path $script:DataDir 'cpamp'
  $targetHasData = (Get-ChildItem -LiteralPath $targetCpamp -Force -ErrorAction SilentlyContinue | Select-Object -First 1) -ne $null
  if ((-not $targetHasData) -and (Test-Path -LiteralPath $legacyCpamp)) {
    Copy-Item -Path (Join-Path $legacyCpamp '*') -Destination $targetCpamp -Force -ErrorAction SilentlyContinue
  }
  $authTarget = Join-Path $script:DataDir 'cpa\auth'
  $authHasData = (Get-ChildItem -LiteralPath $authTarget -Force -Filter '*.codex.cpa.json' -ErrorAction SilentlyContinue | Select-Object -First 1) -ne $null
  $knownAuth = Join-Path $env:USERPROFILE 'Downloads\ccccf12bb9b722bc6334475c50acbf884d11aba7\*.codex.cpa.json'
  if ((-not $authHasData) -and (Test-Path -Path $knownAuth)) {
    Copy-Item -Path $knownAuth -Destination $authTarget -Force
  }
}

function Start-StackProcess {
  param([Parameter(Mandatory=$true)][string]$Name,[Parameter(Mandatory=$true)][string]$FilePath,[string[]]$ArgumentList=@(),[Parameter(Mandatory=$true)][string]$WorkingDirectory,[hashtable]$Environment=@{})
  New-Item -ItemType Directory -Force -Path $script:LogsDir,$script:RunDir | Out-Null
  $pidFile = Join-Path $script:RunDir "$Name.pid"
  if (Test-Path -LiteralPath $pidFile) {
    $pidText = Get-Content -LiteralPath $pidFile -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($pidText) {
      $existing = Get-Process -Id ([int]$pidText) -ErrorAction SilentlyContinue
      if ($existing) { Write-Host "$Name already running: PID $($existing.Id)"; return }
    }
  }
  foreach ($key in $Environment.Keys) { Set-Item -Path "Env:$key" -Value ([string]$Environment[$key]) }
  $stdout = Join-Path $script:LogsDir "$Name.out.log"
  $stderr = Join-Path $script:LogsDir "$Name.err.log"
  $args = @{ FilePath=$FilePath; WorkingDirectory=$WorkingDirectory; RedirectStandardOutput=$stdout; RedirectStandardError=$stderr; WindowStyle='Hidden'; PassThru=$true }
  if ($ArgumentList -and $ArgumentList.Count -gt 0) { $args.ArgumentList = $ArgumentList }
  $process = Start-Process @args
  Set-Content -LiteralPath $pidFile -Value $process.Id -Encoding ascii
  Write-Host "$Name started: PID $($process.Id)"
}

function Stop-StackProcess {
  param([Parameter(Mandatory=$true)][string]$Name)
  $pidFile = Join-Path $script:RunDir "$Name.pid"
  if (-not (Test-Path -LiteralPath $pidFile)) { Write-Host "$Name not running: no PID file"; return }
  $pidText = Get-Content -LiteralPath $pidFile | Select-Object -First 1
  $process = Get-Process -Id ([int]$pidText) -ErrorAction SilentlyContinue
  if ($process) { Stop-Process -Id $process.Id -Force; Write-Host "$Name stopped: PID $($process.Id)" } else { Write-Host "$Name not running: stale PID $pidText" }
  Remove-Item -LiteralPath $pidFile -Force -ErrorAction SilentlyContinue
}

function Start-AuthProxySanitizer {
  Initialize-StackDirs
  $authDir = Join-Path $script:DataDir 'cpa\auth'
  $backupDir = Join-Path $script:BackupsDir 'auth-sanitizer'
  $sanitizer = Join-Path $script:StackRoot 'scripts\auth-proxy-sanitizer.ps1'
  if (-not (Test-Path -LiteralPath $sanitizer)) {
    throw "Auth proxy sanitizer not found: $sanitizer"
  }

  & $sanitizer -AuthDir $authDir -BackupDir $backupDir -Once
  $powershell = Join-Path $PSHOME 'powershell.exe'
  Start-StackProcess -Name 'auth-sanitizer' -FilePath $powershell -ArgumentList @(
    '-NoProfile','-ExecutionPolicy','Bypass','-File',$sanitizer,
    '-AuthDir',$authDir,'-BackupDir',$backupDir
  ) -WorkingDirectory $script:StackRoot
}

function Start-CpaStack {
  Initialize-StackDirs
  Import-StackSecrets
  Sync-ExistingData
  Start-AuthProxySanitizer
  $cpaConfig = Write-CpaConfig
  $cpampConfig = Write-CpampConfig
  $cpaExe = Get-CpaExe
  $cpampHome = Get-CpampHome
  $cpampExe = Join-Path $cpampHome 'cpa-manager-plus.exe'
  Start-StackProcess -Name 'cpa' -FilePath $cpaExe -ArgumentList @('-config', $cpaConfig) -WorkingDirectory (Split-Path -Parent $cpaExe)
  Start-StackProcess -Name 'cpamp' -FilePath $cpampExe -WorkingDirectory $cpampHome -Environment @{
    CPA_MANAGER_ADMIN_KEY = $script:CpampAdminKey
    HTTP_ADDR = '127.0.0.1:18317'
    USAGE_DATA_DIR = (Join-Path $script:DataDir 'cpamp').Replace('\','/')
    USAGE_DB_PATH = (Join-Path $script:DataDir 'cpamp\usage.sqlite').Replace('\','/')
    CPA_MANAGER_DATA_KEY_PATH = (Join-Path $script:DataDir 'cpamp\data.key').Replace('\','/')
  }
}

function Stop-CpaStack {
  Stop-StackProcess 'cpamp'
  Stop-StackProcess 'cpa'
  Stop-StackProcess 'auth-sanitizer'
}

function Show-CpaStackStatus {
  foreach ($name in @('cpa','cpamp','auth-sanitizer')) {
    $pidFile = Join-Path $script:RunDir "$name.pid"
    if (-not (Test-Path -LiteralPath $pidFile)) { Write-Host "${name}: stopped"; continue }
    $pidText = Get-Content -LiteralPath $pidFile | Select-Object -First 1
    $process = Get-Process -Id ([int]$pidText) -ErrorAction SilentlyContinue
    if ($process) { Write-Host "${name}: running PID $($process.Id) $($process.Path)" } else { Write-Host "${name}: stopped (stale PID $pidText)" }
  }
  Get-NetTCPConnection -LocalPort 8317,18317 -ErrorAction SilentlyContinue | Select-Object LocalAddress,LocalPort,State,OwningProcess
}

function Initialize-CpampSetup {
  Import-StackSecrets
  $info = Invoke-RestMethod -Uri 'http://127.0.0.1:18317/usage-service/info' -TimeoutSec 10
  if ($info.setupRequired -eq $true) {
    $body = @{ cpaBaseUrl='http://127.0.0.1:8317'; cpaManagementKey=$script:CpaManagementKey; pollIntervalMs=500; ensureUsageStatisticsEnabled=$true; requestMonitoringEnabled=$true } | ConvertTo-Json
    Invoke-WebRequest -UseBasicParsing -Uri 'http://127.0.0.1:18317/setup' -Method Post -ContentType 'application/json' -Headers @{ Authorization = "Bearer $script:CpampAdminKey" } -Body $body -TimeoutSec 30 | Out-Null
  }
}

function Test-CpaStackHealth {
  Import-StackSecrets
  $panel = Invoke-WebRequest -UseBasicParsing -Uri 'http://127.0.0.1:18317/management.html' -TimeoutSec 10
  $models = Invoke-WebRequest -UseBasicParsing -Uri 'http://127.0.0.1:8317/v1/models' -Headers @{ Authorization = "Bearer $script:CpaClientApiKey" } -TimeoutSec 10
  $config = Invoke-WebRequest -UseBasicParsing -Uri 'http://127.0.0.1:18317/usage-service/config' -Headers @{ Authorization = "Bearer $script:CpampAdminKey" } -TimeoutSec 10
  [pscustomobject]@{ PanelStatus=$panel.StatusCode; ModelsStatus=$models.StatusCode; ManagerConfigStatus=$config.StatusCode }
}
