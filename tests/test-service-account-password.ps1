$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$parseErrors = $null
$syntax = [Management.Automation.Language.Parser]::ParseFile(
    (Join-Path $repo 'scripts/Install-TaskTrackerV3.ps1'), [ref]$null, [ref]$parseErrors)
if ($parseErrors) { throw 'Installer syntax failed.' }
$creation = $syntax.Find({ param($node)
    $node -is [Management.Automation.Language.IfStatementAst] -and
    $node.Clauses[0].Item1.Extent.Text -eq '-not $account'
}, $true)
if (-not $creation) { throw 'Service account creation branch is missing.' }

function Read-Host { param($Prompt, [switch]$AsSecureString) ConvertTo-SecureString 'fixture' -AsPlainText -Force }
function New-LocalUser {
    param($Name, $Password, [switch]$PasswordNeverExpires, $Description)
    if (-not $PasswordNeverExpires) { throw 'New service account password must never expire.' }
    $script:createCalls++
    [pscustomobject]@{ Name = $Name }
}
function Get-LocalUser {
    param($Name, $ErrorAction)
    $script:readCalls++
    [pscustomobject]@{ Name = $Name; PasswordExpires = $script:expiry }
}
$request = [pscustomobject]@{ serviceAccountName = 'Fixture-TT' }
$service = $true
foreach ($expiry in @($null, [datetime]'2030-01-01')) {
    $account = $null
    $createdAccount = $false
    $script:createCalls = 0
    $script:readCalls = 0
    $warnings = @(& { . ([scriptblock]::Create($creation.Extent.Text)) } 3>&1)
    if ($script:createCalls -ne 1 -or $script:readCalls -ne 1) { throw 'Created account was not read back.' }
    if ($null -eq $expiry -and $warnings.Count -ne 0) { throw 'Non-expiring password triggered a warning.' }
    if ($null -ne $expiry -and ($warnings.Count -ne 1 -or
        $warnings[0].Message -notlike "*Fixture-TT*password expires at*")) {
        throw 'Expiring password warning is missing.'
    }
}
$account = [pscustomobject]@{ Name = 'Existing-TT' }
$script:createCalls = 0
$script:readCalls = 0
Invoke-Expression $creation.Extent.Text
if ($script:createCalls -ne 0 -or $script:readCalls -ne 0) { throw 'Existing account entered the creation path.' }
Write-Output 'Service account password creation and warning checks passed'
