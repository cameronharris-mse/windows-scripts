# Accounts to ignore (add any local/admin usernames used for staging)
$excludedUsers = @("superadmin1", "superadmin")

# 1. Get logged-in user
$user = (Get-CimInstance Win32_ComputerSystem).UserName.Split('\')[-1].ToLower()

# Skip if account is in the exclude list
if ([string]::IsNullOrWhiteSpace($user) -or $excludedUsers -contains $user) {
    Write-Output "Admin/Staging login detected ($user). Skipping execution."
    exit 0
}

# 2. Check if rename is already completed or pending reboot
$activeName  = (Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ActiveComputerName' -ErrorAction SilentlyContinue).ComputerName
$pendingName = (Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName' -ErrorAction SilentlyContinue).ComputerName

if ($activeName -like "MSE-*" -or $pendingName -like "MSE-*") {
    Write-Output "Device rename already completed or pending (Active: '$activeName', Pending: '$pendingName'). Skipping execution."
    exit 0
}

# Skip if username doesn't follow 'first.last' format
$parts = $user.Split('.')
if ($parts.Count -lt 2) {
    Write-Output "User '$user' does not match 'first.last' format. Skipping execution."
    exit 0
}

# 3. Format new computer name
$newName = "MSE-$($parts[0][0])$($parts[1])".ToUpper()
if ($newName.Length -gt 15) { $newName = $newName.Substring(0, 15) }

# 4. Rename device
Write-Output "Renaming device from '$activeName' to '$newName'..."
Rename-Computer -NewName $newName -Force

Write-Output "Setting Google Chrome as default browser..."
dism /online /Import-DefaultAppAssociations:C:\Windows\Temp\AppAssoc.xml

# Force reboot
Restart-Computer -Force