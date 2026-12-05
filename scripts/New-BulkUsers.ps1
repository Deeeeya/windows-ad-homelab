<#
.SYNOPSIS
    Creates new domain users from a CSV file.
.DESCRIPTION
    Reads new hires (FirstName, LastName, Department) from a CSV, builds each username (first initial + last name), 
    creates the user in their department OU, and adds them to the matching SG<Department> security group.
.EXAMPLE
    .\New-BulkUsers.ps1 -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)] # Unlocks the '-WhatIf' dry run + some other commands (-Confirm, -Verbose, and -ErrorAction)
param( # defines inputs your script accepts
    [string]$CsvPath = "C:\Scripts\new-hires.csv"
)

Import-Module ActiveDirectory

# Read the new hires and ask for the temporary password
$newHires = Import-Csv -Path $CsvPath
$tempPassword = Read-Host -Prompt "Enter temporary password for new users" -AsSecureString

# Counters for the summary at the end
$created = 0
$skipped = 0
$failed = 0

foreach ($hire in $newHires) {
    
    # Build the username and OU path
    $username = ($hire.FirstName.Substring(0,1) + $hire.LastName).ToLower()
    $ouPath = "OU=$($hire.Department),OU=Employees,OU=DeeyaLabs,DC=deeyalabs,DC=internal"

    # Safety check: skip users who already exist / 'Filter' searches for a match. If nothing is found, it returns nothing (which counts as $false) instead of throwing an error the way -Identity would.
    if (Get-ADUser -Filter "SamAccountName -eq '$username'") { # 'eq' means "equals", PowerShell's version of '=='
        Write-Host "SKIPPED: $username already exists" -ForegroundColor Yellow
        $skipped++
        continue # skip the rest and go to the next person
    }

    $userParams = @{
        Name = "$($hire.FirstName) $($hire.LastName)"
        GivenName = $hire.FirstName 
        Surname = $hire.LastName
        SamAccountName = $username
        UserPrincipalName = "$username@deeyalabs.internal"
        Path = $ouPath
        Department = $hire.Department
        AccountPassword = $tempPassword
        ChangePasswordAtLogon = $true
        Enabled = $true
    }

    # Only make changes if this is NOT a -WhatIf dry run
    if ($PSCmdlet.ShouldProcess($username, "Create user in $($hire.Department)")) {
            try {
                New-ADUser @userParams -ErrorAction Stop
                Add-ADGroupMember -Identity "SG-$($hire.Department)" -Members $username -ErrorAction Stop
                Write-Host "CREATED: $username in $($hire.Department)" -ForegroundColor Green
                $created++
            }
            catch {
                Write-Host "FAILED: $username - $($_.Exception.Message)" -ForegroundColor Red
                $failed++
            }
    }
}

Write-Host ""
Write-Host "Summary: $created created, $skipped skipped, $failed failed" -ForegroundColor Cyan