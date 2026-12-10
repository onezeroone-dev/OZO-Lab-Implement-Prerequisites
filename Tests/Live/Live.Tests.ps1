<#
    .SYNOPSIS
    Opt-in live tests for the parts of ozo-lab-implement-prerequisites that mocks can't prove: the admin-only folder ACL, ownership and the checks of an existing lab folder on a real file system, and the ADK installer check against real Microsoft downloads.
    .DESCRIPTION
    Invoke-UnitTests.ps1 never runs these tests. Run them in an elevated session, opted in with OZO_LIVE_TESTS set to 1. The ADK installer tests also need paths to a real Windows ADK installer (adksetup.exe from https://go.microsoft.com/fwlink/?linkid=2289980) and a real Windows Driver Kit installer (wdksetup.exe from https://go.microsoft.com/fwlink/?linkid=2128854); without them, those two tests are skipped:

        $Env:OZO_LIVE_TESTS = "1"
        $Container = New-PesterContainer -Path .\Tests\Live -Data @{ AdkInstaller = "C:\Temp\adksetup.exe"; WdkInstaller = "C:\Temp\wdksetup.exe" }
        Invoke-Pester -Container $Container -Tag Live -Output Detailed

    Manual check for rebuild day (not automated): on the AD lab's Windows 11 client, sign in as a standard domain user, open PowerShell as administrator with domain admin credentials (over the shoulder), and run ozo-lab-implement-prerequisites -Installation. Expect a prompt naming both accounts; Y must add the standard user (check with Get-LocalGroupMember -SID S-1-5-32-578), and a rerun after signing out and in must not prompt again. Repeat with -WhatIf (no prompt; the Declined message names the -Member command) and with pwsh -NonInteractive (no prompt; the elevated account is added).

    The tests dot-source the script to load its class without running it, so OZO 1.9.1 and OZOLogger 1.2.1 must be installed. They create two folders under $Env:TEMP, one of them holding junctions that point only inside it, and remove both in AfterAll, removing the junctions first. They never run either installer, never enable a feature and never touch the network configuration.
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
    If ($Elevated -eq $false -Or $Env:OZO_LIVE_TESTS -ne "1") {
        throw "Run the live tests elevated, with `$Env:OZO_LIVE_TESTS set to 1, and for the ADK installer tests -Data @{ AdkInstaller = '<adksetup.exe>'; WdkInstaller = '<wdksetup.exe>' }."
    }
    $script:LiveEnabled = $true
    $script:LiveAdk = $AdkInstaller
    $script:LiveWdk = $WdkInstaller
    $script:ScriptPath = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath "..\..\ozo-lab-implement-prerequisites.ps1")).ProviderPath
    $script:Folder = Join-Path -Path $Env:TEMP -ChildPath ("ozo-lab-live-" + [Guid]::NewGuid().Guid)
    $script:AclRoot = Join-Path -Path $Env:TEMP -ChildPath ("ozo-lab-live-acl-" + [Guid]::NewGuid().Guid)
    $script:Junctions = [System.Collections.Generic.List[String]]::new()
    $script:UserSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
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
    # Determine if the run was opted in
    If ($script:LiveEnabled -eq $true) {
        # Remove the junctions first, without following them; Windows PowerShell 5.1 can delete a junction's target when it removes a folder recursively
        ForEach ($Junction in $script:Junctions) {
            If ([System.IO.Directory]::Exists($Junction) -eq $true) { [System.IO.Directory]::Delete($Junction) }
        }
        # Remove the test folders
        ForEach ($Path in @($script:Folder, $script:AclRoot)) {
            If ((Test-Path -LiteralPath $Path) -eq $true) { Remove-Item -LiteralPath $Path -Recurse -Force }
        }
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

Describe "Ownership and existing lab folders on a real file system (PaulBlart step 4 F)" -Tag "Live" {
    BeforeAll {
        # New-LiveLabTree function; creates the folders a complete lab folder needs, and a file
        Function New-LiveLabTree {
            [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper; it writes only under the folder in $Env:TEMP that these tests create.')]
            Param ([String]$Path)
            ForEach ($Item in @("Builds\Windows Client", "Builds\Windows Server", "Builds\AlmaLinux", "Builds\Debian", "WIM\Windows Client", "WIM\Windows Server", "ISO", "Mount")) {
                $null = New-Item -ItemType Directory -Path (Join-Path -Path $Path -ChildPath $Item) -Force
            }
            Set-Content -LiteralPath (Join-Path -Path $Path -ChildPath "README.md") -Value "OZO Lab"
        }
        # Set-LiveOwner function; sets one item's owner, which an elevated session may set to itself or to Administrators
        Function Set-LiveOwner {
            [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper; it changes owners only under the folder in $Env:TEMP that these tests create.')]
            Param ([String]$Path, [String]$Sid)
            $Acl = Get-Acl -LiteralPath $Path
            $Acl.SetOwner((New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList $Sid))
            Set-Acl -LiteralPath $Path -AclObject $Acl
        }
        # Get-LiveLastResult function; returns the result EnsureLabAcl just recorded
        Function Get-LiveLastResult {
            $script:Runner.Results[$script:Runner.Results.Count - 1]
        }
        # Create the parent folder, which inherits the ACL of $Env:TEMP, and a junction target inside it
        $null = New-Item -ItemType Directory -Path $script:AclRoot
        $script:Target = Join-Path -Path $script:AclRoot -ChildPath "target"
        $null = New-Item -ItemType Directory -Path $script:Target
        # Create a lab folder the way the script does: admin-only from the start, then owned by Administrators throughout
        $script:Good = Join-Path -Path $script:AclRoot -ChildPath "good"
        $script:Runner.NewSecureDirectory($script:Good)
        New-LiveLabTree -Path $script:Good
        # Make one item owned by the running account, so the owner change has something to change whatever the default-owner policy is
        Set-LiveOwner -Path (Join-Path -Path $script:Good -ChildPath "README.md") -Sid $script:UserSid
        $script:Runner.SetAdministratorsOwner($script:Good)
    }
    It "makes Administrators the owner of every item in a real tree" {
        ForEach ($Path in @(@($script:Good) + @(Get-ChildItem -LiteralPath $script:Good -Recurse -Force | ForEach-Object { $_.FullName }))) {
            (Get-Acl -LiteralPath $Path).GetOwner([System.Security.Principal.SecurityIdentifier]).Value | Should -Be "S-1-5-32-544" -Because $Path
        }
    }
    It "trusts a complete folder owned by Administrators that only administrators can change" {
        $script:Runner.EnsureLabAcl("Live", $script:Good)
        (Get-LiveLastResult).Status | Should -Be "Satisfied"
    }
    It "refuses a complete folder that the running account owns" {
        $Path = Join-Path -Path $script:AclRoot -ChildPath "user-owned"
        New-LiveLabTree -Path $Path
        Set-LiveOwner -Path $Path -Sid $script:UserSid
        $script:Runner.EnsureLabAcl("Live", $Path)
        (Get-LiveLastResult).Status | Should -Be "Failed"
        (Get-LiveLastResult).Message | Should -Match "isn't owned by Administrators or SYSTEM"
    }
    It "refuses a folder owned by Administrators that other accounts can change, holding an item the running account owns, and leaves its ACL alone" {
        $Path = Join-Path -Path $script:AclRoot -ChildPath "loose"
        New-LiveLabTree -Path $Path
        Set-LiveOwner -Path $Path -Sid "S-1-5-32-544"
        Set-LiveOwner -Path (Join-Path -Path $Path -ChildPath "ISO") -Sid $script:UserSid
        $Before = (Get-Acl -LiteralPath $Path).Sddl
        $script:Runner.EnsureLabAcl("Live", $Path)
        (Get-LiveLastResult).Status | Should -Be "Failed"
        (Get-LiveLastResult).Message | Should -Match "it inherits permissions from the folder above it"
        (Get-Acl -LiteralPath $Path).Sddl | Should -Be $Before
    }
    It "gives the operator its access on a real tree: read and list in ISO, Modify inside Builds, no DELETE on Builds\Windows Client itself, nothing in Mount (D20)" {
        # Use a made-up user SID as a stand-in operator; it isn't an administrator, and nothing resolves it
        $Operator = "S-1-5-21-1111111111-2222222222-3333333333-1001"
        $Path = Join-Path -Path $script:AclRoot -ChildPath "layout"
        $script:Runner.NewSecureDirectory($Path)
        New-LiveLabTree -Path $Path
        Set-Content -LiteralPath (Join-Path -Path $Path -ChildPath "ISO\a.iso") -Value "iso"
        Set-Content -LiteralPath (Join-Path -Path $Path -ChildPath "Builds\Windows Client\Autounattend.xml") -Value "xml"
        $script:Runner.SetAdministratorsOwner($Path)
        $null = $script:Runner.SetLabLayout($Path, $Operator, $true)
        # Get-OperatorRight function; adds up the operator's Allow rights that apply to one item, inherited entries included
        Function Get-OperatorRight {
            Param ([String]$Item)
            [Int64] $Mask = 0
            ForEach ($Rule in @((Get-Acl -LiteralPath $Item).GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]))) {
                If ($Rule.IdentityReference.Value -eq $Operator -and "$($Rule.AccessControlType)" -eq "Allow" -and ($Rule.PropagationFlags -band [System.Security.AccessControl.PropagationFlags]::InheritOnly) -eq 0) { $Mask = $Mask -bor [Int64][Int32]$Rule.FileSystemRights }
            }
            $Mask
        }
        $Read = [Int64][System.Security.AccessControl.FileSystemRights]::ReadAndExecute
        $Modify = [Int64][System.Security.AccessControl.FileSystemRights]::Modify
        ((Get-OperatorRight (Join-Path -Path $Path -ChildPath "ISO\a.iso")) -band $Read) | Should -Be $Read
        ((Get-OperatorRight (Join-Path -Path $Path -ChildPath "ISO\a.iso")) -band [Int64][System.Security.AccessControl.FileSystemRights]::WriteData) | Should -Be 0
        ((Get-OperatorRight (Join-Path -Path $Path -ChildPath "Builds\Windows Client\Autounattend.xml")) -band $Modify) | Should -Be $Modify
        ((Get-OperatorRight (Join-Path -Path $Path -ChildPath "Builds\Windows Client")) -band [Int64][System.Security.AccessControl.FileSystemRights]::Delete) | Should -Be 0
        # On each Builds folder itself: the inherited read and list, plus exactly create files and folders and write attributes and extended attributes (0x116); Synchronize grants no write
        ForEach ($Build in @("Builds\Windows Client", "Builds\Windows Server", "Builds\AlmaLinux", "Builds\Debian")) {
            ((Get-OperatorRight (Join-Path -Path $Path -ChildPath $Build)) -band $Read) | Should -Be $Read -Because "$Build itself"
            ((Get-OperatorRight (Join-Path -Path $Path -ChildPath $Build)) -band (-bnot ($Read -bor [Int64]0x100000))) | Should -Be ([Int64]0x116) -Because "$Build itself"
        }
        Get-OperatorRight (Join-Path -Path $Path -ChildPath "Mount") | Should -Be 0
        (Get-Acl -LiteralPath (Join-Path -Path $Path -ChildPath "Mount")).AreAccessRulesProtected | Should -BeTrue
        # The folder passes the check for that operator, and a second layout pass finds nothing to change
        $script:Runner.TargetSid = $Operator
        Try {
            $script:Runner.EnsureLabAcl("Live", $Path)
            (Get-LiveLastResult).Status | Should -Be "Satisfied"
            @($script:Runner.SetLabLayout($Path, $Operator, $false)).Count | Should -Be 0
        } Finally {
            $script:Runner.TargetSid = $script:UserSid
        }
    }
    It "refuses a trusted folder that holds a real junction" {
        $Link = Join-Path -Path $script:Good -ChildPath "ISO\link"
        $script:Junctions.Add($Link)
        $null = New-Item -ItemType Junction -Path $Link -Target $script:Target
        $script:Runner.EnsureLabAcl("Live", $script:Good)
        (Get-LiveLastResult).Status | Should -Be "Failed"
        (Get-LiveLastResult).Message | Should -Match ([Regex]::Escape("'" + $Link + "' is a junction or symbolic link"))
        [System.IO.Directory]::Delete($Link)
    }
    It "accepts a trusted folder with a real junction directly under Mount, which is checked but not searched (PaulBlart step 4 C trade-off)" {
        $Link = Join-Path -Path $script:Good -ChildPath "Mount\Documents and Settings"
        $script:Junctions.Add($Link)
        $null = New-Item -ItemType Junction -Path $Link -Target $script:Target
        $script:Runner.EnsureLabAcl("Live", $script:Good)
        (Get-LiveLastResult).Status | Should -Be "Satisfied"
        [System.IO.Directory]::Delete($Link)
    }
    It "refuses a lab folder that is itself a real junction to a trusted folder" {
        $Link = Join-Path -Path $script:AclRoot -ChildPath "link-to-good"
        $script:Junctions.Add($Link)
        $null = New-Item -ItemType Junction -Path $Link -Target $script:Good
        $script:Runner.EnsureLabAcl("Live", $Link)
        (Get-LiveLastResult).Status | Should -Be "Failed"
        (Get-LiveLastResult).Message | Should -Match "it is a junction or symbolic link"
        [System.IO.Directory]::Delete($Link)
    }
}

Describe "ADK installer check on real downloads (PaulBlart M1)" -Tag "Live" {
    It "accepts the Windows ADK installer" -Skip:([String]::IsNullOrEmpty($AdkInstaller)) {
        $script:Runner.TestAdkInstaller($script:LiveAdk) | Should -BeNullOrEmpty
    }
    It "refuses the Windows Driver Kit installer that the old link now serves" -Skip:([String]::IsNullOrEmpty($WdkInstaller)) {
        $script:Runner.TestAdkInstaller($script:LiveWdk) | Should -Match "Windows Driver Kit"
    }
}
