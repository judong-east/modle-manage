. "$PSScriptRoot\scripts\common.ps1"
Start-CpaStack
Start-Sleep -Seconds 2
Initialize-CpampSetup
Test-CpaStackHealth | Format-List
