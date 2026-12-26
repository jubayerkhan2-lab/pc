$ErrorActionPreference = "Stop"
$PcDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$SyncScript = Join-Path $PcDir "sync-github.ps1"
$TaskName = "FDrive-Daily-GitHub-Sync"

$action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$SyncScript`""
$trigger = New-ScheduledTaskTrigger -Daily -At 4:00AM
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries

Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Settings $settings -Description "Daily 4:00 AM sync of F:\ repos to GitHub" -Force | Out-Null
Write-Host "Registered scheduled task '$TaskName' to run daily at 4:00 AM." -ForegroundColor Green
Get-ScheduledTask -TaskName $TaskName | Select-Object TaskName, State
