$apiKey  = "7eb79e1ba61de4dee4b1d17337039052512ee5ae"
$groupId = "Staging-Windows"

# Accounts to ignore (add any local/admin usernames used for staging)
$excludedUsers = @("superadmin1", "superadmin")

# 1. Get logged-in user
$user = (Get-CimInstance Win32_ComputerSystem).UserName.Split('\')[-1].ToLower()

# Skip if account is in the exclude list
if ([string]::IsNullOrWhiteSpace($user) -or $excludedUsers -contains $user) {
    Write-Output "Admin/Staging login detected ($user). Skipping execution."
    exit 0
}

# Skip if username doesn't follow 'first.last' format
$parts = $user.Split('.')
if ($parts.Count -lt 2) {
    Write-Output "User '$user' does not match 'first.last' format. Skipping execution."
    exit 0
}

# 2. Format new computer name
$newName = "MSE-$($parts[0][0])$($parts[1])".ToUpper()
if ($newName.Length -gt 15) { $newName = $newName.Substring(0, 15) }

# 3. Rename device
Rename-Computer -NewName $newName -Force

# 4. Remove from JumpCloud Staging Group (Unbinds this script permanently)
$systemId = (Get-Content "$env:ProgramData\JumpCloud\agent.json" -Raw | ConvertFrom-Json).systemId
$headers  = @{ "x-api-key" = $apiKey; "Content-Type" = "application/json" }
$body     = @{ op = "remove"; type = "system"; id = $systemId } | ConvertTo-Json

Invoke-RestMethod -Uri "https://console.jumpcloud.com/api/v2/systemgroups/$groupId/members" -Method Post -Headers $headers -Body $body