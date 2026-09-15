[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$stateFile = "$env:ProgramData\staging_state.txt"
$stage     = if (Test-Path $stateFile) { Get-Content $stateFile } else { 0 }

# --- INITIAL SETUP: Register task to resume script on boot ---
if ($stage -eq 0) {
    $action  = New-ScheduledTaskAction -Execute "PowerShell.exe" -Argument "-ExecutionPolicy Bypass -File `"$PSCommandPath`""
    $trigger = New-ScheduledTaskTrigger -AtStartup
    Register-ScheduledTask -TaskName "JumpCloudStaging" -Action $action -Trigger $trigger -User "NT AUTHORITY\SYSTEM" -RunLevel Highest -Force
    
    Set-Content -Path $stateFile -Value "1"
    $stage = 1
}

# --- STAGE 1: Install Agent, Group Assignment, and Rename ---
if ($stage -eq 1) {
    $ConnectKey = "7eb79e1ba61de4dee4b1d17337039052512ee5ae"
    $apiKey     = "jca_2dFQtdtGH5mDuwqXVYcyyh997iDCVNK47vC1"
    $groupId    = "6aa4585b70451200016178de"

    # Install JumpCloud Agent
    Write-Host "STAGE 1: Installing JumpCloud Agent..." -ForegroundColor Cyan
    $JCInstallerScript = Join-Path $env:TEMP "InstallWindowsAgent.ps1"
    Invoke-RestMethod -Uri 'https://raw.githubusercontent.com/TheJumpCloud/support/master/scripts/windows/InstallWindowsAgent.ps1' -OutFile $JCInstallerScript
    & $JCInstallerScript -JumpCloudConnectKey $ConnectKey
    Remove-Item -Path $JCInstallerScript -Force -ErrorAction SilentlyContinue

    # Wait up to 30 seconds for JumpCloud agent config file
    $conf = "C:\Program Files\JumpCloud\Plugins\Contrib\jcagent.conf"
    for ($i = 0; -not (Test-Path $conf) -and $i -lt 15; $i++) { Start-Sleep -Seconds 2 }

    # Extract system key and add device to staging group via API
    $systemId = (Get-Content $conf -Raw | ConvertFrom-Json).systemKey
    $headers  = @{ "x-api-key" = $apiKey; "Content-Type" = "application/json" }
    $body     = @{ op = "add"; type = "system"; id = $systemId } | ConvertTo-Json

    Invoke-RestMethod -Uri "https://console.jumpcloud.com/api/v2/systemgroups/$groupId/members" -Method Post -Headers $headers -Body $body

    # Rename Computer
    Write-Host "Renaming Computer..." -ForegroundColor Cyan
    $serial  = (Get-CimInstance Win32_Bios).SerialNumber -replace '[^a-zA-Z0-9]', ''
    $newName = "STG-$serial".ToUpper()
    if ($newName.Length -gt 15) { $newName = $newName.Substring(0, 15) }
    Rename-Computer -NewName $newName -Force

    # Advance to Stage 2 and reboot so the name change & agent take effect cleanly
    Set-Content -Path $stateFile -Value "2"
    Write-Host "Stage 1 Complete. Rebooting..." -ForegroundColor Green
    Restart-Computer -Force
    exit 0
}

# --- STAGE 2: Windows & Lenovo Updates ---
if ($stage -eq 2) {
    Write-Host "STAGE 2: Waiting for Internet Connection..." -ForegroundColor Cyan
    while (-not (Test-Connection -ComputerName "8.8.8.8" -Count 1 -Quiet)) { Start-Sleep -Seconds 3 }

    # Install Windows Updates
    Write-Host "Installing Windows Updates..." -ForegroundColor Cyan
    Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.208 -Force -ErrorAction SilentlyContinue
    Install-Module -Name PSWindowsUpdate -Force -Confirm:$false -SkipPublisherCheck
    Import-Module PSWindowsUpdate
    Get-WindowsUpdate -AcceptAll -Install -IgnoreReboot

    # Install Lenovo System & Driver Updates
    Write-Host "Installing Lenovo System/Driver Updates..." -ForegroundColor Cyan
    Install-Module -Name LSUClient -Force -Confirm:$false -SkipPublisherCheck
    Import-Module LSUClient
    $LenovoUpdates = Get-LSUpdate
    if ($LenovoUpdates) {
        Install-LSUpdate -Package $LenovoUpdates -NoReboot
    }

    # Clean up state file & scheduled task only after updates complete
    Remove-Item -Path $stateFile -Force -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName "JumpCloudStaging" -Confirm:$false

    Write-Host "All steps complete. Final restart..." -ForegroundColor Green
    Restart-Computer -Force
}