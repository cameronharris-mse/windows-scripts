# Install JumpCloud Agent
$ConnectKey = "7eb79e1ba61de4dee4b1d17337039052512ee5ae"
$apiKey     = "jca_2dFQtdtGH5mDuwqXVYcyyh997iDCVNK47vC1"
$groupId    = "6aa4585b70451200016178de"

Write-Host "Installing JumpCloud Agent..." -ForegroundColor Cyan
$JCInstallerScript = Join-Path $env:TEMP "InstallWindowsAgent.ps1"
Invoke-RestMethod -Uri 'https://raw.githubusercontent.com/TheJumpCloud/support/master/scripts/windows/InstallWindowsAgent.ps1' -OutFile $JCInstallerScript
& $JCInstallerScript -JumpCloudConnectKey $ConnectKey
Remove-Item -Path $JCInstallerScript -Force -ErrorAction SilentlyContinue

# Add Device to Staging Group
while (-not (Test-Path "$env:ProgramData\JumpCloud\agent.json")) { Start-Sleep -Seconds 3 }
$systemId = (Get-Content "$env:ProgramData\JumpCloud\agent.json" -Raw | ConvertFrom-Json).systemId

$headers  = @{ "x-api-key" = $apiKey; "Content-Type" = "application/json" }
$body     = @{ op = "add"; type = "system"; id = $systemId } | ConvertTo-Json
Invoke-RestMethod -Uri "https://console.jumpcloud.com/api/v2/systemgroups/$groupId/members" -Method Post -Headers $headers -Body $body

# Rename the laptop
$serial  = (Get-CimInstance Win32_Bios).SerialNumber -replace '[^a-zA-Z0-9]', ''
$newName = "STG-$serial".ToUpper()
if ($newName.Length -gt 15) { $newName = $newName.Substring(0, 15) }
Rename-Computer -NewName $newName -Force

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

# Reboot System
Write-Host "All steps complete. Restarting computer..." -ForegroundColor Green
Restart-Computer -Force