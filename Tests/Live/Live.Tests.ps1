<#
    .SYNOPSIS
    Opt-in live tests for the parts of ozo-lab-implement-prerequisites that mocks can't prove: the admin-only folder ACL and the ADK installer check against real Microsoft downloads.
    .DESCRIPTION
    Invoke-UnitTests.ps1 never runs these tests. Run them in an elevated session, opted in with OZO_LIVE_TESTS set to 1, with paths to a real Windows ADK installer (adksetup.exe from https://go.microsoft.com/fwlink/?linkid=2289980) and a real Windows Driver Kit installer (wdksetup.exe from https://go.microsoft.com/fwlink/?linkid=2128854):

        $Env:OZO_LIVE_TESTS = "1"
        $Container = New-PesterContainer -Path .\Tests\Live -Data @{ AdkInstaller = "C:\Temp\adksetup.exe"; WdkInstaller = "C:\Temp\wdksetup.exe" }
        Invoke-Pester -Container $Container -Tag Live -Output Detailed

    Manual check for rebuild day (not automated): on the AD lab's Windows 11 client, sign in as a standard domain user, open PowerShell as administrator with domain admin credentials (over the shoulder), and run ozo-lab-implement-prerequisites -Installation. Expect a prompt naming both accounts; Y must add the standard user (check with Get-LocalGroupMember -SID S-1-5-32-578), and a rerun after signing out and in must not prompt again. Repeat with -WhatIf (no prompt; the Declined message names the -Member command) and with pwsh -NonInteractive (no prompt; the elevated account is added).

    The tests dot-source the script to load its class without running it. They create one folder under $Env:TEMP and remove it in AfterAll. They never run either installer, never enable a feature and never touch the network configuration.
    .PARAMETER AdkInstaller
    Specifies a real Windows ADK installer, which the check must accept.
    .PARAMETER WdkInstaller
    Specifies a real Windows Driver Kit installer, which the check must refuse.
#>

# Parameters
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '', Justification = 'The parameters are used in the BeforeAll and It blocks, which the rule cannot follow.')]
Param (
    [Parameter(Mandatory = $false)][String]$AdkInstaller = "",
    [Parameter(Mandatory = $false)][String]$WdkInstaller = ""
)

BeforeAll {
    # Control variable; AfterAll cleans up only when this is true
    $script:LiveEnabled = $false
    $Elevated = (New-Object -TypeName Security.Principal.WindowsPrincipal -ArgumentList ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    # Determine if the run is not opted in
    If ($Elevated -eq $false -Or $Env:OZO_LIVE_TESTS -ne "1" -Or [String]::IsNullOrEmpty($AdkInstaller) -Or [String]::IsNullOrEmpty($WdkInstaller)) {
        throw "Run the live tests elevated, with `$Env:OZO_LIVE_TESTS set to 1 and -Data @{ AdkInstaller = '<adksetup.exe>'; WdkInstaller = '<wdksetup.exe>' }."
    }
    $script:LiveEnabled = $true
    $script:LiveAdk = $AdkInstaller
    $script:LiveWdk = $WdkInstaller
    $script:ScriptPath = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath "..\..\ozo-lab-implement-prerequisites.ps1")).ProviderPath
    $script:Folder = Join-Path -Path $Env:TEMP -ChildPath ("ozo-lab-live-" + [Guid]::NewGuid().Guid)
    # Dot-source the script in a child scope to load the class, and build an instance with a fake logger
    $script:Runner = & {
        . $script:ScriptPath -Installation
        $Instance = [OZOLabPrerequisites]::new("Installation", @{}, [String[]]@(), $null, $false, $false, "")
        $Logger = [PSCustomObject]@{}
        $Logger | Add-Member -MemberType ScriptMethod -Name Write -Value { Param ([String]$Message, [String]$Level) }
        $Instance.ozoLogger = $Logger
        $Instance
    }
}

AfterAll {
    # Determine if the run was opted in; remove the test folder
    If ($script:LiveEnabled -eq $true -And (Test-Path -LiteralPath $script:Folder) -eq $true) {
        Remove-Item -LiteralPath $script:Folder -Recurse -Force
    }
}

Describe "Admin-only folder on a real file system" -Tag "Live" {
    It "creates the folder owned by Administrators with only Administrators and SYSTEM in a protected ACL" {
        $script:Runner.NewSecureDirectory($script:Folder)
        $Acl = Get-Acl -LiteralPath $script:Folder
        $Acl.GetOwner([System.Security.Principal.SecurityIdentifier]).Value | Should -Be "S-1-5-32-544"
        $Acl.AreAccessRulesProtected | Should -BeTrue
        @($Acl.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]) | ForEach-Object { $_.IdentityReference.Value } | Sort-Object -Unique) | Should -Be @("S-1-5-18", "S-1-5-32-544")
    }
    It "refuses to create a folder that already exists" {
        { $script:Runner.NewSecureDirectory($script:Folder) } | Should -Throw
    }
}

Describe "ADK installer check on real downloads (PaulBlart M1)" -Tag "Live" {
    It "accepts the Windows ADK installer" {
        $script:Runner.TestAdkInstaller($script:LiveAdk) | Should -BeNullOrEmpty
    }
    It "refuses the Windows Driver Kit installer that the old link now serves" {
        $script:Runner.TestAdkInstaller($script:LiveWdk) | Should -Match "Windows Driver Kit"
    }
}
