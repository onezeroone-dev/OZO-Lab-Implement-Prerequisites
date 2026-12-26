<#
    .SYNOPSIS
    Test doubles for the OZO-Lab-Implement-Prerequisites unit tests: command stubs, a fake logger, a fake host (Hyper-V feature, local group, switches, adapters, addresses, NATs, downloads, ADK installer) and a copy of the script that can run unelevated.
    .DESCRIPTION
    Dot-source this script in a BeforeAll block, call New-OZOScriptUnderTest once and Add-OZOTestFailClosedMock once, then call Add-OZOTestMock in a BeforeEach block and Restore-OZOTestEnvironmentVariable in an AfterEach block.

    The script declares #Requires -RunAsAdministrator and #Requires -Modules for exactly OZO 1.11.0, OZOLogger 1.2.1 and OZOFiles 1.4.0. New-OZOScriptUnderTest writes a copy without the #Requires lines, and reading the command line from the fake host, under the Pester TestDrive; the script itself is not changed, and the tests check that its #Requires lines are still there. This file loads those exact versions from the module repositories' Git tags (OZOTestModules.ps1), never a working tree, an installed copy or a copy from the PowerShell Gallery. The script's calls to Get-OZOUserInteractive, Get-OZOYesNo, Get-OZOPendingReboot, Save-OZODownload and New-OZOLogger are mocked; the other module functions run for real, with the CIM and signature commands they call mocked inside the OZO module (Mock -ModuleName OZO). New-OZODirectoryWithSecurity runs for real on the TestDrive, with an ACL the unelevated test account can own (Get-OZOTestDirectorySecurity).

    Safeguards: this script throws in an elevated session; Add-OZOTestFailClosedMock makes every command that changes the host or reaches the network throw unless a test mocks it, and every CIM call inside the OZO module too; Add-OZOTestMock points $Env:TEMP at the TestDrive; and New-OZOTestEnvironment puts every path under the TestDrive.

    The fake host lives in one global variable, $global:OZOTestState, because the mocks run while the script under test is running, where $script: is that script's scope. Remove-OZOTestState deletes it in AfterAll.
#>

# Parameters
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidGlobalVars', '', Justification = 'The mocks run inside the script under test, where $script: is that script''s scope; one global holds the fake host and is removed in AfterAll.')]
Param ()

# Determine if the session is elevated
If ((New-Object -TypeName Security.Principal.WindowsPrincipal -ArgumentList ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -eq $true) {
    # Session is elevated; throw, so no test runs where a mock that failed to load could change the host
    throw "Run the unit tests in a session that isn't elevated. They mock every change and never need Administrator rights."
}

# Load the exact OZO, OZOLogger and OZOFiles versions the script requires, from their Git tags; this throws if Git, a repository or a tag is missing
. (Join-Path -Path $PSScriptRoot -ChildPath "OZOTestModules.ps1")

# Set the parameters of the stub functions, for commands that aren't installed; the stubs only need the parameters that the script passes
$script:OZOTestStubParameters = [Ordered]@{
    "New-OZOLogger"                 = ''
    "Get-OZOUserInteractive"        = ''
    "Get-OZOYesNo"                  = ''
    "Get-WindowsOptionalFeature"    = '[Switch]$Online, [String]$FeatureName'
    "Enable-WindowsOptionalFeature" = '[Switch]$Online, [String]$FeatureName, [Switch]$All, [Switch]$NoRestart'
    "Get-WindowsFeature"            = '$Name'
    "Install-WindowsFeature"        = '$Name, [Switch]$IncludeManagementTools'
    "Get-LocalGroup"                = '$SID, $Name'
    "Get-LocalGroupMember"          = '$Group, $SID'
    "Add-LocalGroupMember"          = '$Group, $Member'
    "Get-VMSwitch"                  = ''
    "New-VMSwitch"                  = '$Name, $SwitchType'
    "Get-NetAdapter"                = ''
    "Get-NetIPAddress"              = '$AddressFamily'
    "New-NetIPAddress"              = '$IPAddress, $PrefixLength, $InterfaceIndex'
    "Get-NetNat"                    = ''
    "New-NetNat"                    = '$Name, $InternalIPInterfaceAddressPrefix'
}

# Record the stubs this file defines, so Remove-OZOTestState can remove them
$global:OZOTestStubNames = [System.Collections.Generic.List[String]]::new()
# Iterate over the commands to define a stub for each one that isn't installed
ForEach ($CommandName in $script:OZOTestStubParameters.Keys) {
    # Determine if the command is unavailable
    If ($null -eq (Get-Command -Name $CommandName -ErrorAction SilentlyContinue)) {
        # Command is unavailable; build a stub that throws, so that the tests can mock it
        $StubBody = '[CmdletBinding(SupportsShouldProcess = $true)] Param (' + $script:OZOTestStubParameters[$CommandName] + ') Process { throw "Stub; every test mocks this command." }'
        $null = New-Item -Path ("Function:\global:" + $CommandName) -Value ([ScriptBlock]::Create($StubBody)) -Force
        $global:OZOTestStubNames.Add($CommandName)
    }
}

# Define Get-OZOTestCertificate globally, because the Get-AuthenticodeSignature mock that calls it runs for the OZO module; it returns a real certificate, made in memory and cached, whose subject and issuer are the given names, so Test-OZOMicrosoftSignature reads them as it would from a real signature
$global:OZOTestCertificates = @{}
$null = New-Item -Path "Function:\global:Get-OZOTestCertificate" -Force -Value {
    Param ([String]$Subject, [String]$Issuer)
    [String] $Key = $Subject + "|" + $Issuer
    # Determine if the certificate isn't made yet
    If ($global:OZOTestCertificates.ContainsKey($Key) -eq $false) {
        # Make a certificate authority with the issuer's name, then a certificate it signs with the subject's name; RSA.Create and CertificateRequest work in .NET Framework 4.7.2 and later, and in .NET
        $Hash = [System.Security.Cryptography.HashAlgorithmName]::SHA256
        $Padding = [System.Security.Cryptography.RSASignaturePadding]::Pkcs1
        $AuthorityRequest = New-Object -TypeName System.Security.Cryptography.X509Certificates.CertificateRequest -ArgumentList $Issuer, ([System.Security.Cryptography.RSA]::Create()), $Hash, $Padding
        $AuthorityRequest.CertificateExtensions.Add((New-Object -TypeName System.Security.Cryptography.X509Certificates.X509BasicConstraintsExtension -ArgumentList $true, $false, 0, $true))
        $Authority = $AuthorityRequest.CreateSelfSigned([DateTimeOffset]::Now.AddDays(-1), [DateTimeOffset]::Now.AddDays(1))
        $Request = New-Object -TypeName System.Security.Cryptography.X509Certificates.CertificateRequest -ArgumentList $Subject, ([System.Security.Cryptography.RSA]::Create()), $Hash, $Padding
        $global:OZOTestCertificates[$Key] = $Request.Create($Authority, [DateTimeOffset]::Now.AddHours(-1), [DateTimeOffset]::Now.AddHours(1), [Byte[]](1, 2, 3, 4))
    }
    # Return the certificate without unrolling it
    , $global:OZOTestCertificates[$Key]
}

# Set the commands that change the host or reach the network, and the parameter types each mock must remove so fake objects bind; with RSAT's ServerManager installed, Windows PowerShell 5.1 turns Install-WindowsFeature's -Name string into a Feature object, so the mock's filters wouldn't match "Hyper-V"
$script:OZOTestGuardedCommands = [Ordered]@{
    "Enable-WindowsOptionalFeature" = @()
    "Install-WindowsFeature"        = @("Name")
    "Add-LocalGroupMember"          = @("Group", "Member")
    "Get-LocalGroupMember"          = @("Group")
    "New-VMSwitch"                  = @()
    "New-NetIPAddress"              = @()
    "New-NetNat"                    = @()
    "Restart-Computer"              = @()
    "Start-Process"                 = @()
    "Invoke-WebRequest"             = @()
    "Save-OZODownload"              = @()
    "Invoke-RestMethod"             = @()
    "Set-Acl"                       = @("AclObject")
    "Invoke-CimMethod"              = @("InputObject")
}

# New-OZOScriptUnderTest function
Function New-OZOScriptUnderTest {
    <#
        .SYNOPSIS
        Writes a copy of ozo-lab-implement-prerequisites.ps1 without its #Requires lines under the Pester TestDrive and returns its path.
        .EXAMPLE
        $script:ScriptUnderTest = New-OZOScriptUnderTest
        Creates the copy and stores its path.
    #>

    # Parameters
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper; it writes files under the Pester TestDrive only.')]
    [CmdletBinding()]
    [OutputType([String])]
    Param ()
    # Read the script and remove only its #Requires lines
    $SourcePath = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath "..\..\ozo-lab-implement-prerequisites.ps1")).ProviderPath
    $SourceText = (Get-Content -LiteralPath $SourcePath -Raw) -replace '(?m)^#Requires .*\r?$', ''
    # Read the command line from the fake host instead of from the process running Pester, so the tests behave the same whether or not Pester runs under -NonInteractive; Script.Tests.ps1 checks that the real script reads the real command line
    $Probe = '[OZOLabPrerequisites]::TestNonInteractive([System.Environment]::GetCommandLineArgs())'
    # Determine if the call to replace is missing
    If ($SourceText.IndexOf($Probe) -lt 0) {
        throw "The script no longer reads the command line as the tests expect; update New-OZOScriptUnderTest."
    }
    $SourceText = $SourceText.Replace($Probe, '[OZOLabPrerequisites]::TestNonInteractive($global:OZOTestState.CommandLineArgs)')
    # Record the ACL that each new folder is created with, and create it with one the unelevated test account can use; an unelevated account can neither own a folder as Administrators nor write into an admin-only one, and the real New-OZODirectoryWithSecurity still runs, with its own checks
    $Create = '-Security (New-OZOAdminOnlyDirectorySecurity) -CreateParents:$CreateParents'
    # Determine if the call to replace is missing, or appears more than once
    If (([Regex]::Matches($SourceText, [Regex]::Escape($Create))).Count -ne 1) {
        throw "The script no longer creates its folders as the tests expect; update New-OZOScriptUnderTest."
    }
    $SourceText = $SourceText.Replace($Create, '-Security (Get-OZOTestDirectorySecurity -Path $Path -CreateParents $CreateParents -Requested (New-OZOAdminOnlyDirectorySecurity)) -CreateParents:$CreateParents')
    # Write the copy, keeping the file name
    $Folder = Join-Path -Path $TestDrive -ChildPath "ScriptUnderTest"
    $null = New-Item -ItemType Directory -Path $Folder -Force
    $Path = Join-Path -Path $Folder -ChildPath "ozo-lab-implement-prerequisites.ps1"
    Set-Content -LiteralPath $Path -Value $SourceText -Encoding Ascii
    return $Path
}

# New-OZOTestLogger function
Function New-OZOTestLogger {
    <#
        .SYNOPSIS
        Creates a fake OZOLogger object that records messages instead of writing events.
        .EXAMPLE
        $Logger = New-OZOTestLogger
        Creates a fake logger.
    #>

    # Parameters
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper; it builds objects in memory only.')]
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    Param ()
    # Create the logger with an empty message list and a Write method
    $Logger = [PSCustomObject]@{ Messages = [System.Collections.Generic.List[PSCustomObject]]::new() }
    $Logger | Add-Member -MemberType ScriptMethod -Name Write -Value {
        Param ([String]$Message, [String]$Level)
        $this.Messages.Add([PSCustomObject]@{ Level = $Level; Message = $Message })
    }
    return $Logger
}

# New-OZOTestEnvironment function
Function New-OZOTestEnvironment {
    <#
        .SYNOPSIS
        Creates a fresh folder under the Pester TestDrive and returns the script parameters for one mode.
        .DESCRIPTION
        For -Mode Customization, the parameters point the ADK tools, the lab folder and the downloads at the folder; the ADK tools don't exist yet. For -Mode Installation, the two custom ISOs are created. The switch name is not set, so the switch fallback runs.
        .PARAMETER Mode
        Specifies the mode: Customization or Installation.
        .EXAMPLE
        $Parameters = New-OZOTestEnvironment -Mode Customization
        Creates the folder and returns a hashtable to splat onto the script.
    #>

    # Parameters
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper; it writes files under the Pester TestDrive only.')]
    [CmdletBinding()]
    [OutputType([Hashtable])]
    Param (
        [Parameter(Mandatory = $true)][ValidateSet("Customization", "Installation")][String]$Mode
    )
    # Create the folder
    $Root = Join-Path -Path $TestDrive -ChildPath ([Guid]::NewGuid().Guid)
    $null = New-Item -ItemType Directory -Path $Root -Force
    $global:OZOTestState.Root = $Root
    # Determine the mode
    If ($Mode -eq "Customization") {
        # Customization; record the ADK tool paths so the fake installer can create them
        $global:OZOTestState.OscdimgExePath = Join-Path -Path $Root -ChildPath "ADK\oscdimg.exe"
        $global:OZOTestState.SimExePath = Join-Path -Path $Root -ChildPath "ADK\imgmgr.exe"
        return @{
            Customization  = $true
            OscdimgExePath = $global:OZOTestState.OscdimgExePath
            SimExePath     = $global:OZOTestState.SimExePath
            WinAdkFileUri  = "https://adk.invalid/adksetup"
            LabPath        = Join-Path -Path $Root -ChildPath "ozo-lab"
            LabReleaseUri  = "https://api.invalid/repos/onezeroone-dev/OZO-Lab/releases/tags/v0.0.0"
            LabReleaseCommit = "0123abcdef0123abcdef0123abcdef0123abcdef"
            EvaluationISOs = @{
                "client-evaluation.iso" = "https://iso.invalid/client"
                "server-evaluation.iso" = @{ Uri = "https://iso.invalid/server"; Sha256 = (Get-OZOTestContentHash -Content "https://iso.invalid/server") }
            }
            LinuxISOs      = @{
                "almalinux.iso" = @{ Uri = @("https://iso.invalid/alma", "https://archive.invalid/alma"); Sha256 = (Get-OZOTestContentHash -Content "https://iso.invalid/alma") }
                "debian.iso"    = @{ Uri = "https://iso.invalid/debian"; Sha256 = (Get-OZOTestContentHash -Content "https://iso.invalid/debian") }
            }
        }
    }
    # Installation; create both custom ISOs
    $Client = Join-Path -Path $Root -ChildPath "OZO-AD-Lab-Windows-Client.iso"
    $Server = Join-Path -Path $Root -ChildPath "OZO-AD-Lab-Windows-Server.iso"
    $null = New-Item -ItemType File -Path $Client, $Server -Force
    return @{
        Installation   = $true
        CustomISOPaths = @($Client, $Server)
    }
}

# Get-OZOTestContentHash function
Function Get-OZOTestContentHash {
    <#
        .SYNOPSIS
        Returns the SHA-256 hash of the bytes that the fake Save-OZOLabDownload writes for a URI: the URI itself, in ASCII.
        .PARAMETER Content
        Specifies the content.
        .EXAMPLE
        Get-OZOTestContentHash -Content "https://iso.invalid/server"
        Returns the hash of the fake download of that URI.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([String])]
    Param (
        [Parameter(Mandatory = $true)][String]$Content
    )
    # Hash the ASCII bytes
    $Sha = [System.Security.Cryptography.SHA256]::Create()
    Try {
        return (($Sha.ComputeHash([System.Text.Encoding]::ASCII.GetBytes($Content)) | ForEach-Object { $_.ToString("X2") }) -join "")
    } Finally {
        $Sha.Dispose()
    }
}

# Add-OZOTestFailClosedMock function
Function Add-OZOTestFailClosedMock {
    <#
        .SYNOPSIS
        Mocks every command that changes the host or reaches the network to throw, so a command without a specific mock fails closed.
        .DESCRIPTION
        Call it in a BeforeAll block. The specific mocks from Add-OZOTestMock, defined later in BeforeEach, take precedence.
        .EXAMPLE
        BeforeAll { Add-OZOTestFailClosedMock }
        Makes every unmocked state-changing command throw.
    #>

    # Parameters
    [CmdletBinding()]
    Param ()
    # Iterate over the guarded commands to mock each one to throw
    ForEach ($CommandName in $script:OZOTestGuardedCommands.Keys) {
        $Remove = @($script:OZOTestGuardedCommands[$CommandName])
        # Determine if parameter types must be removed
        If ($Remove.Count -gt 0) {
            Mock -CommandName $CommandName -RemoveParameterType $Remove -MockWith { throw "Unmocked command; the unit tests must never change the host or reach the network." }
        } Else {
            Mock -CommandName $CommandName -MockWith { throw "Unmocked command; the unit tests must never change the host or reach the network." }
        }
    }
    # Make the CIM and signature commands that the OZO module's functions call throw unless a test mocks them inside the module, so a module function never reads the real host
    Mock -CommandName Get-CimInstance -ModuleName OZO -MockWith { throw "Unmocked command in the OZO module; the unit tests must never read the real host." }
    Mock -CommandName Invoke-CimMethod -ModuleName OZO -RemoveParameterType InputObject -MockWith { throw "Unmocked command in the OZO module; the unit tests must never read the real host." }
    Mock -CommandName Get-AuthenticodeSignature -ModuleName OZO -MockWith { throw "Unmocked command in the OZO module; the unit tests must never read the real host." }
}

# Add-OZOTestMock function
Function Add-OZOTestMock {
    <#
        .SYNOPSIS
        Resets the fake host and mocks every command the script calls.
        .DESCRIPTION
        Call it in a BeforeEach block. The default fake host is ready: Hyper-V enabled, the user in Hyper-V Administrators, vmms running, the "OZO Lab NAT" switch with 172.16.1.1/24 and its NAT, no pending-restart keys. Tests change $global:OZOTestState (through Get-OZOTestState) before running the script. It also points $Env:TEMP at a fresh TestDrive folder; call Restore-OZOTestEnvironmentVariable in AfterEach.
        .EXAMPLE
        BeforeEach { Add-OZOTestMock }
        Resets the fake host before each test.
    #>

    # Parameters
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper; it changes test state and a process environment variable only.')]
    [CmdletBinding()]
    Param ()
    # Point TEMP at a fresh TestDrive folder, keeping the real value to restore
    $Temp = Join-Path -Path $TestDrive -ChildPath ("temp-" + [Guid]::NewGuid().Guid)
    $null = New-Item -ItemType Directory -Path $Temp -Force
    # Determine if the real TEMP is not saved yet
    If ($null -eq (Get-Variable -Name OZOTestRealTemp -Scope Global -ErrorAction SilentlyContinue)) {
        $global:OZOTestRealTemp = $Env:TEMP
        $global:OZOTestRealSystemDrive = $Env:SystemDrive
    }
    $Env:TEMP = $Temp
    # Reset the fake host
    $global:OZOTestState = [PSCustomObject]@{
        Root                = $null
        Temp                = $Temp
        Interactive         = $true
        YesNo               = "n"
        FeatureState        = "Enabled"
        FeatureRestartField = "Possible"
        FeatureMissing      = $false
        EnableRestartNeeded = $true
        ProductType         = 1
        ServerState         = "Available"
        ServerMissing       = $false
        ServerRestartNeeded = "Yes"
        ServerSuccess       = $true
        UserSid             = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        GroupMembers        = [System.Collections.Generic.List[String]]@([Security.Principal.WindowsIdentity]::GetCurrent().User.Value)
        AdminMembers        = [System.Collections.Generic.List[PSCustomObject]]@([PSCustomObject]@{ Name = "Admin"; SID = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value; ObjectClass = "User" })
        AdminListFails      = $false
        HypervisorPresent   = $true
        CommandLineArgs     = [String[]]@("pwsh.dll", "-NoProfile", "-File", "script.ps1")
        ExplorerMissing     = $false
        Explorers           = $null
        DesktopSid          = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        Profiles            = @{}
        OwnerReturnValue    = 0
        VmmsStatus          = "Running"
        Switches            = [System.Collections.Generic.List[PSCustomObject]]@([PSCustomObject]@{ Name = "OZO Lab NAT"; SwitchType = "Internal" }, [PSCustomObject]@{ Name = "Default Switch"; SwitchType = "Internal" })
        Adapters            = [System.Collections.Generic.List[PSCustomObject]]@([PSCustomObject]@{ Name = "vEthernet (OZO Lab NAT)"; ifIndex = 21 }, [PSCustomObject]@{ Name = "vEthernet (Default Switch)"; ifIndex = 22 })
        Addresses           = [System.Collections.Generic.List[PSCustomObject]]@([PSCustomObject]@{ IPAddress = "172.16.1.1"; InterfaceIndex = 21; PrefixLength = 24 })
        Nats                = [System.Collections.Generic.List[PSCustomObject]]@([PSCustomObject]@{ Name = "OZO Lab NAT"; InternalIPInterfaceAddressPrefix = "172.16.1.0/24" })
        PendingKey          = $false
        PendingSignals      = $null
        PendingFails        = $false
        OscdimgExePath      = $null
        SimExePath          = $null
        SignatureStatus     = "Valid"
        SignerSubject       = "CN=Microsoft Corporation, O=Microsoft Corporation, L=Redmond, S=Washington, C=US"
        SignerIssuer        = "CN=Microsoft Windows Code Signing PCA 2024, O=Microsoft Corporation, C=US"
        AdkProduct          = "Windows Assessment and Deployment Kit"
        AdkFinishes         = $true
        AdkExitCode         = 0
        AdkCreatesTools     = $true
        AdkKilled           = $false
        FailDownloads       = [System.Collections.Generic.List[String]]::new()
        Release             = [PSCustomObject]@{ zipball_url = "https://zip.invalid/zipball" }
        ArchiveFolders      = @("onezeroone-dev-OZO-Lab-0123abc")
        ArchiveIncomplete   = $false
        ArchiveWithoutLinux = $false
        Acl                 = (New-OZOTestAdminOnlyAcl)
        Acls                = @{}
        Owners              = @{}
        NewDirectories      = [System.Collections.Generic.List[PSCustomObject]]::new()
        LocalGroupSids      = [System.Collections.Generic.List[String]]::new()
        Logger              = (New-OZOTestLogger)
    }
    # Mock the OZO and OZOLogger functions
    Mock -CommandName New-OZOLogger -MockWith { $global:OZOTestState.Logger }
    Mock -CommandName Get-OZOUserInteractive -MockWith { $global:OZOTestState.Interactive }
    Mock -CommandName Get-OZOYesNo -MockWith { $global:OZOTestState.YesNo }
    # Mock the feature commands
    Mock -CommandName Get-WindowsOptionalFeature -MockWith {
        # Determine if the feature is missing
        If ($global:OZOTestState.FeatureMissing -eq $true) {
            return $null
        }
        [PSCustomObject]@{ FeatureName = $FeatureName; State = $global:OZOTestState.FeatureState; RestartRequired = $global:OZOTestState.FeatureRestartField }
    }
    Mock -CommandName Enable-WindowsOptionalFeature -MockWith {
        $global:OZOTestState.FeatureState = "EnablePending"
        [PSCustomObject]@{ RestartNeeded = $global:OZOTestState.EnableRestartNeeded }
    }
    # Mock the Windows edition and the Windows Server role commands
    Mock -CommandName Get-CimInstance -MockWith { [PSCustomObject]@{ ProductType = $global:OZOTestState.ProductType } } -ParameterFilter { $ClassName -eq "Win32_OperatingSystem" }
    Mock -CommandName Get-WindowsFeature -MockWith {
        # Determine if the role is missing; return only the related roles, as a wildcard match would
        If ($global:OZOTestState.ServerMissing -eq $true) {
            return [PSCustomObject]@{ Name = ($Name + "-Tools"); InstallState = "Available" }
        }
        [PSCustomObject]@{ Name = ($Name + "-Tools"); InstallState = "Installed" }
        [PSCustomObject]@{ Name = $Name; InstallState = $global:OZOTestState.ServerState }
    }
    Mock -CommandName Install-WindowsFeature -MockWith {
        $global:OZOTestState.ServerState = "InstallPending"
        [PSCustomObject]@{ Success = $global:OZOTestState.ServerSuccess; RestartNeeded = $global:OZOTestState.ServerRestartNeeded; ExitCode = "SuccessRestartRequired" }
    }
    # Mock the local group commands
    # Get-LocalGroup knows the Hyper-V Administrators group and the local groups in LocalGroupSids; anything else isn't found
    Mock -CommandName Get-LocalGroup -MockWith {
        If ("$SID" -eq "S-1-5-32-578" -Or $Name -eq "Hyper-V Administrators") {
            return [PSCustomObject]@{ Name = "Hyper-V Administrators"; SID = "S-1-5-32-578" }
        }
        If ($global:OZOTestState.LocalGroupSids -contains "$SID") {
            return [PSCustomObject]@{ Name = "Some Local Group"; SID = "$SID" }
        }
        Write-Error -Message "Group was not found."
    }
    Mock -CommandName Get-LocalGroupMember -RemoveParameterType Group -MockWith {
        # Determine if the Administrators group is listed by SID
        If ("$SID" -eq "S-1-5-32-544") {
            # Determine if listing it should fail
            If ($global:OZOTestState.AdminListFails -eq $true) {
                throw "Injected Administrators listing failure"
            }
            return $global:OZOTestState.AdminMembers.ToArray()
        }
        ForEach ($MemberSid in $global:OZOTestState.GroupMembers) { [PSCustomObject]@{ Name = "Member"; SID = $MemberSid; ObjectClass = "User" } }
    }
    Mock -CommandName Add-LocalGroupMember -RemoveParameterType Group, Member -MockWith { $global:OZOTestState.GroupMembers.Add([String]$Member) }
    # Mock the service and pending-restart checks; Test-Path is never mocked, so it runs for real on the TestDrive
    Mock -CommandName Get-CimInstance -MockWith { [PSCustomObject]@{ HypervisorPresent = $global:OZOTestState.HypervisorPresent } } -ParameterFilter { $ClassName -eq "Win32_ComputerSystem" }
    # Mock the desktop-account lookup that Get-OZODesktopUserSid makes inside the OZO module: explorer.exe in this session, and its owner SID
    # Explorers, when set, lists fake explorer.exe processes, each with ExecutablePath and OwnerSid; otherwise there is one, Windows' own, owned by DesktopSid
    # Under -WhatIf, GetOwnerSid returns nothing unless the call turns -WhatIf off, as the real Invoke-CimMethod does
    Mock -CommandName Get-CimInstance -ModuleName OZO -MockWith { If ($global:OZOTestState.ExplorerMissing -eq $false) { If ($null -ne $global:OZOTestState.Explorers) { $global:OZOTestState.Explorers } Else { [PSCustomObject]@{ Name = "explorer.exe"; ExecutablePath = (Join-Path -Path $Env:SystemRoot -ChildPath "explorer.exe") } } } } -ParameterFilter { $ClassName -eq "Win32_Process" }
    Mock -CommandName Invoke-CimMethod -ModuleName OZO -RemoveParameterType InputObject -MockWith { If ($WhatIfPreference -eq $true -and -not ($PesterBoundParameters.ContainsKey("WhatIf") -and $PesterBoundParameters["WhatIf"] -eq $false)) { return }; $Sid = $global:OZOTestState.DesktopSid; If ($null -ne $InputObject.PSObject.Properties["OwnerSid"]) { $Sid = $InputObject.OwnerSid }; [PSCustomObject]@{ ReturnValue = $global:OZOTestState.OwnerReturnValue; Sid = $Sid } } -ParameterFilter { $MethodName -eq "GetOwnerSid" }
    # Profiles lists fake user profiles by SID, for Get-OZOUserDownloadsPath inside the OZO module; an account not in it has none
    Mock -CommandName Get-CimInstance -ModuleName OZO -MockWith { ForEach ($Sid in @($global:OZOTestState.Profiles.Keys)) { If ($Filter -eq ("SID='" + $Sid + "'")) { [PSCustomObject]@{ LocalPath = $global:OZOTestState.Profiles[$Sid] } } } } -ParameterFilter { $ClassName -eq "Win32_UserProfile" }
    Mock -CommandName Get-Service -MockWith { [PSCustomObject]@{ Name = "vmms"; Status = $global:OZOTestState.VmmsStatus } } -ParameterFilter { $Name -eq "vmms" }
    # Mock the pending-restart check; PendingSignals, when set, are the signals; otherwise PendingKey gives the Component Based Servicing signal; PendingFails makes the check throw
    Mock -CommandName Get-OZOPendingReboot -MockWith {
        If ($global:OZOTestState.PendingFails -eq $true) { throw "Injected pending-restart failure" }
        [String[]] $Signals = @()
        If ($null -ne $global:OZOTestState.PendingSignals) { $Signals = [String[]]$global:OZOTestState.PendingSignals } ElseIf ($global:OZOTestState.PendingKey -eq $true) { $Signals = [String[]]@("Component Based Servicing") }
        [PSCustomObject]@{ RestartPending = ($Signals.Count -gt 0); Signals = $Signals; PendingFileRename = $false }
    }
    # Mock the network commands
    Mock -CommandName Get-VMSwitch -MockWith { $global:OZOTestState.Switches.ToArray() }
    Mock -CommandName New-VMSwitch -MockWith {
        $global:OZOTestState.Switches.Add([PSCustomObject]@{ Name = $Name; SwitchType = "$SwitchType" })
        $global:OZOTestState.Adapters.Add([PSCustomObject]@{ Name = ("vEthernet (" + $Name + ")"); ifIndex = (40 + $global:OZOTestState.Adapters.Count) })
        [PSCustomObject]@{ Name = $Name }
    }
    Mock -CommandName Get-NetAdapter -MockWith { $global:OZOTestState.Adapters.ToArray() }
    Mock -CommandName Get-NetIPAddress -MockWith { $global:OZOTestState.Addresses.ToArray() }
    Mock -CommandName New-NetIPAddress -MockWith { $global:OZOTestState.Addresses.Add([PSCustomObject]@{ IPAddress = $IPAddress; InterfaceIndex = [Int32]@($InterfaceIndex)[0]; PrefixLength = [Int32]$PrefixLength }) }
    Mock -CommandName Get-NetNat -MockWith { $global:OZOTestState.Nats.ToArray() }
    Mock -CommandName New-NetNat -MockWith { $global:OZOTestState.Nats.Add([PSCustomObject]@{ Name = $Name; InternalIPInterfaceAddressPrefix = $InternalIPInterfaceAddressPrefix }) }
    # Mock the restart
    Mock -CommandName Restart-Computer -MockWith { }
    # Mock the downloads; the fake download writes the URI as the file's content, under the TestDrive only
    Mock -CommandName Save-OZODownload -MockWith {
        # Determine if the path is outside the TestDrive
        If ([System.IO.Path]::GetFullPath($OutFile).StartsWith([System.IO.Path]::GetFullPath($TestDrive), [System.StringComparison]::OrdinalIgnoreCase) -eq $false) {
            throw ("Fake Save-OZODownload refused a path outside the TestDrive: " + $OutFile)
        }
        Set-Content -LiteralPath $OutFile -Value $Uri -NoNewline -Encoding Ascii
        # Determine if this download should fail part-way; the partial file stays, as after a dropped connection
        If ($global:OZOTestState.FailDownloads -contains [String]$Uri) {
            throw "Injected download failure"
        }
    }
    Mock -CommandName Invoke-RestMethod -MockWith { $global:OZOTestState.Release }
    # Mock Expand-Archive; it creates the release folders under the destination, and fails like Windows PowerShell 5.1's when -Confirm is passed at all, which then asks before creating each folder, even with -Confirm:$false (D32)
    Mock -CommandName Expand-Archive -MockWith {
        If ($PesterBoundParameters.ContainsKey("Confirm")) { throw "Fake Expand-Archive: -Confirm was passed, so Windows PowerShell 5.1's Expand-Archive would ask before creating each folder (D32)" }
        ForEach ($Folder in $global:OZOTestState.ArchiveFolders) {
            $Top = Join-Path -Path $DestinationPath -ChildPath $Folder
            $Items = @("Builds\Windows Client\OZO AD Lab", "Builds\Windows Server\OZO AD Lab", "Builds\AlmaLinux", "Builds\Debian", "WIM\Windows Client", "WIM\Windows Server", "ISO")
            # Determine if the archive should be incomplete
            If ($global:OZOTestState.ArchiveIncomplete -eq $true) {
                $Items = @("Builds\Windows Client")
            }
            # Determine if the archive should be from before the Linux folders
            If ($global:OZOTestState.ArchiveWithoutLinux -eq $true) {
                $Items = @($Items | Where-Object { @("Builds\AlmaLinux", "Builds\Debian") -notcontains $_ })
            }
            ForEach ($Item in $Items) { $null = New-Item -ItemType Directory -Path (Join-Path -Path $Top -ChildPath $Item) -Force }
            Set-Content -LiteralPath (Join-Path -Path $Top -ChildPath "README.md") -Value "OZO Lab"
        }
    }
    # Mock the ACL commands; Set-Acl only records the access list it was given in Acls (by path), so no test changes a real ACL
    Mock -CommandName Set-Acl -RemoveParameterType AclObject -MockWith {
        $Saved = New-Object -TypeName System.Security.AccessControl.DirectorySecurity
        $Saved.SetSecurityDescriptorSddlForm($AclObject.GetSecurityDescriptorSddlForm([System.Security.AccessControl.AccessControlSections]::Access), [System.Security.AccessControl.AccessControlSections]::Access)
        # Record it under the final path: the script moves its staging folder (<lab>.<8 hex digits>.partial) into place with Directory.Move, which keeps the ACLs
        $global:OZOTestState.Acls[([String]$LiteralPath -replace '\.[0-9a-f]{8}\.partial(?=\\|$)', '')] = $Saved
    }
    # Get-Acl returns the fake access rules from Acls (by full path) or Acl, with the owner from Owners (by full path) or Administrators by default
    Mock -CommandName Get-Acl -MockWith {
        $Source = $global:OZOTestState.Acl
        If ($global:OZOTestState.Acls.ContainsKey([String]$LiteralPath)) { $Source = $global:OZOTestState.Acls[[String]$LiteralPath] }
        $Security = New-Object -TypeName System.Security.AccessControl.DirectorySecurity
        $Security.SetSecurityDescriptorSddlForm($Source.GetSecurityDescriptorSddlForm([System.Security.AccessControl.AccessControlSections]::Access), [System.Security.AccessControl.AccessControlSections]::Access)
        [String] $Owner = "S-1-5-32-544"
        If ($global:OZOTestState.Owners.ContainsKey([String]$LiteralPath)) { $Owner = $global:OZOTestState.Owners[[String]$LiteralPath] }
        $Security.SetOwner((New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList $Owner))
        $Security
    }
    # Mock the ADK installer checks and the installer; Test-OZOMicrosoftSignature runs for real and reads the names from a real certificate, made in memory with the fake host's subject and issuer
    Mock -CommandName Get-AuthenticodeSignature -ModuleName OZO -MockWith {
        [PSCustomObject]@{ Status = $global:OZOTestState.SignatureStatus; SignerCertificate = (Get-OZOTestCertificate -Subject $global:OZOTestState.SignerSubject -Issuer $global:OZOTestState.SignerIssuer) }
    }
    Mock -CommandName Get-Item -MockWith { [PSCustomObject]@{ VersionInfo = [PSCustomObject]@{ ProductName = $global:OZOTestState.AdkProduct } } } -ParameterFilter { "$LiteralPath" -like "*adksetup.exe" }
    Mock -CommandName Start-Process -MockWith {
        # Determine if the fake installer creates the tools
        If ($global:OZOTestState.AdkFinishes -eq $true -And $global:OZOTestState.AdkCreatesTools -eq $true) {
            ForEach ($Tool in @($global:OZOTestState.OscdimgExePath, $global:OZOTestState.SimExePath)) {
                $null = New-Item -ItemType File -Path $Tool -Force
            }
        }
        $Process = [PSCustomObject]@{ Handle = 1; ExitCode = $global:OZOTestState.AdkExitCode }
        $Process | Add-Member -MemberType ScriptMethod -Name WaitForExit -Value { Param ([Int32]$Milliseconds) $null = $Milliseconds; $global:OZOTestState.AdkFinishes }
        $Process | Add-Member -MemberType ScriptMethod -Name Kill -Value { $global:OZOTestState.AdkKilled = $true }
        $Process
    }
}

# New-OZOTestAdminOnlyAcl function
Function New-OZOTestAdminOnlyAcl {
    <#
        .SYNOPSIS
        Builds a protected ACL that gives only Administrators and SYSTEM full control, independently of the script, for the fake Get-Acl.
        .EXAMPLE
        (Get-OZOTestState).Acl = New-OZOTestAdminOnlyAcl
        Makes the fake lab folder admin-only.
    #>

    # Parameters
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper; it builds an object in memory only.')]
    [CmdletBinding()]
    [OutputType([System.Security.AccessControl.DirectorySecurity])]
    Param ()
    $Security = New-Object -TypeName System.Security.AccessControl.DirectorySecurity
    $Security.SetAccessRuleProtection($true, $false)
    ForEach ($Sid in @("S-1-5-32-544", "S-1-5-18")) {
        $Security.AddAccessRule((New-Object -TypeName System.Security.AccessControl.FileSystemAccessRule -ArgumentList (New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList $Sid), "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow"))
    }
    return $Security
}

# New-OZOTestLooseAcl function
Function New-OZOTestLooseAcl {
    <#
        .SYNOPSIS
        Builds an ACL like New-OZOTestAdminOnlyAcl, plus explicit Allow entries that the script never gives, for the fake Get-Acl.
        .PARAMETER Sid
        Specifies the SIDs to give the extra rights to. The default is Authenticated Users (S-1-5-11).
        .PARAMETER Rights
        Specifies the rights to give. The default is Modify.
        .EXAMPLE
        (Get-OZOTestState).Acl = New-OZOTestLooseAcl
        Makes the fake lab folder changeable by Authenticated Users.
    #>

    # Parameters
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper; it builds an object in memory only.')]
    [CmdletBinding()]
    [OutputType([System.Security.AccessControl.DirectorySecurity])]
    Param (
        [Parameter(Mandatory = $false)][String[]]$Sid = @("S-1-5-11"),
        [Parameter(Mandatory = $false)][System.Security.AccessControl.FileSystemRights]$Rights = "Modify"
    )
    $Security = New-OZOTestAdminOnlyAcl
    ForEach ($Item in $Sid) {
        $Security.AddAccessRule((New-Object -TypeName System.Security.AccessControl.FileSystemAccessRule -ArgumentList (New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList $Item), $Rights, "ContainerInherit,ObjectInherit", "None", "Allow"))
    }
    return $Security
}

# Get-OZOTestDirectorySecurity function
Function Get-OZOTestDirectorySecurity {
    <#
        .SYNOPSIS
        Records the ACL the script asked to create a folder with, and returns one that the unelevated test account can own and use.
        .DESCRIPTION
        New-OZOScriptUnderTest puts this function between the script's New-OZOAdminOnlyDirectorySecurity and New-OZODirectoryWithSecurity calls. It adds the path, the requested owner, whether the requested ACL is protected and names only Administrators and SYSTEM, and whether missing parent folders are created, to NewDirectories in the fake host. It returns a protected ACL owned by, and giving full control to, the account running the tests.
        .PARAMETER Path
        Specifies the folder being created.
        .PARAMETER Requested
        Specifies the ACL the script asked for.
        .PARAMETER CreateParents
        Specifies whether the script asked for missing parent folders to be created.
        .EXAMPLE
        Get-OZOTestDirectorySecurity -Path $Path -Requested $Security
        Records the request and returns the test account's ACL.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([System.Security.AccessControl.DirectorySecurity])]
    Param (
        [Parameter(Mandatory = $true)][String]$Path,
        [Parameter(Mandatory = $true)][System.Security.AccessControl.DirectorySecurity]$Requested,
        [Parameter(Mandatory = $false)][Boolean]$CreateParents = $false
    )
    # Record the request
    $Identities = @($Requested.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]) | ForEach-Object { $_.IdentityReference.Value } | Sort-Object -Unique)
    $global:OZOTestState.NewDirectories.Add([PSCustomObject]@{
        Path          = $Path
        Owner         = $Requested.GetOwner([System.Security.Principal.SecurityIdentifier]).Value
        AdminOnly     = ($Requested.AreAccessRulesProtected -eq $true -and ($Identities -join ",") -eq "S-1-5-18,S-1-5-32-544")
        CreateParents = $CreateParents
    })
    # Build the test account's ACL
    $User = [Security.Principal.WindowsIdentity]::GetCurrent().User
    $Security = New-Object -TypeName System.Security.AccessControl.DirectorySecurity
    $Security.SetOwner($User)
    $Security.SetAccessRuleProtection($true, $false)
    $Security.AddAccessRule((New-Object -TypeName System.Security.AccessControl.FileSystemAccessRule -ArgumentList $User, "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow"))
    # Return it
    return $Security
}

# Restore-OZOTestEnvironmentVariable function
Function Restore-OZOTestEnvironmentVariable {
    <#
        .SYNOPSIS
        Restores $Env:TEMP and $Env:SystemDrive after a test.
        .EXAMPLE
        AfterEach { Restore-OZOTestEnvironmentVariable }
        Restores the real values.
    #>

    # Parameters
    [CmdletBinding()]
    Param ()
    # Determine if the real values were saved
    If ($null -ne (Get-Variable -Name OZOTestRealTemp -Scope Global -ErrorAction SilentlyContinue)) {
        $Env:TEMP = $global:OZOTestRealTemp
        $Env:SystemDrive = $global:OZOTestRealSystemDrive
    }
}

# Assert-OZOTestMockReach function
Function Assert-OZOTestMockReach {
    <#
        .SYNOPSIS
        Checks that the mocks reach the script's class methods, and throws if they don't.
        .DESCRIPTION
        Runs the script copy with the fake session not interactive, so the script stops after its environment check and can't reach any command that changes the host, even if the mocks fail.
        .PARAMETER Path
        Specifies the path of the script copy from New-OZOScriptUnderTest.
        .EXAMPLE
        Assert-OZOTestMockReach -Path $script:ScriptUnderTest
        Throws if the class methods don't see the mocks.
    #>

    # Parameters
    [CmdletBinding()]
    Param (
        [Parameter(Mandatory = $true)][String]$Path
    )
    # Run the script with the session not interactive
    $global:OZOTestState.Interactive = $false
    $null = & $Path -Installation -CustomISOPaths (Join-Path -Path $TestDrive -ChildPath ([Guid]::NewGuid().Guid))
    # Determine if the mock was not reached
    If (@($global:OZOTestState.Logger.Messages).Count -eq 0) {
        throw "The mocks don't reach the script's class methods. Run the tests in a new session."
    }
}

# Get-OZOTestState function
Function Get-OZOTestState {
    <#
        .SYNOPSIS
        Returns the fake host that the mocks read and change.
        .EXAMPLE
        (Get-OZOTestState).FeatureState = "Disabled"
        Makes the fake Hyper-V feature disabled.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    Param ()
    return $global:OZOTestState
}

# Remove-OZOTestState function
Function Remove-OZOTestState {
    <#
        .SYNOPSIS
        Removes the global fake host, the saved environment variables, the stubs and the folder the module tags were extracted to.
        .EXAMPLE
        AfterAll { Remove-OZOTestState }
        Cleans up after the tests in a file.
    #>

    # Parameters
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper; it removes test variables only.')]
    [CmdletBinding()]
    Param ()
    # Restore the environment variables and remove the globals
    Restore-OZOTestEnvironmentVariable
    ForEach ($Name in @("OZOTestState", "OZOTestRealTemp", "OZOTestRealSystemDrive", "OZOTestCertificates")) {
        Remove-Variable -Name $Name -Scope Global -ErrorAction SilentlyContinue
    }
    # Remove the global certificate helper
    Remove-Item -Path "Function:\global:Get-OZOTestCertificate" -ErrorAction SilentlyContinue
    # Remove the folder the module tags were extracted to; the next test file extracts them again
    Remove-OZOTestPinnedModule
    # Determine if stubs were defined
    If ($null -ne (Get-Variable -Name OZOTestStubNames -Scope Global -ErrorAction SilentlyContinue)) {
        ForEach ($CommandName in $global:OZOTestStubNames) {
            Remove-Item -Path ("Function:\global:" + $CommandName) -ErrorAction SilentlyContinue
        }
        Remove-Variable -Name OZOTestStubNames -Scope Global -ErrorAction SilentlyContinue
    }
}

# Get-OZOTestLogMessage function
Function Get-OZOTestLogMessage {
    <#
        .SYNOPSIS
        Returns the messages that the fake logger recorded, optionally only those of one level.
        .PARAMETER Level
        Specifies the level to return: Information, Warning or Error. By default, messages of every level are returned.
        .EXAMPLE
        Get-OZOTestLogMessage -Level Warning
        Returns the warnings.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([String])]
    Param (
        [Parameter(Mandatory = $false)][ValidateSet("Information", "Warning", "Error")][String]$Level
    )
    $global:OZOTestState.Logger.Messages | Where-Object { [String]::IsNullOrEmpty($Level) -or $_.Level -eq $Level } | ForEach-Object { $_.Message }
}

# Invoke-OZOScriptUnderTest function
Function Invoke-OZOScriptUnderTest {
    <#
        .SYNOPSIS
        Runs the script copy with parameters and returns its result objects and exit code.
        .PARAMETER Path
        Specifies the path of the script copy.
        .PARAMETER Parameters
        Specifies the parameters to splat.
        .EXAMPLE
        $Run = Invoke-OZOScriptUnderTest -Path $script:ScriptUnderTest -Parameters $Parameters
        Runs the script; $Run.Results holds the result objects and $Run.ExitCode the exit code.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    Param (
        [Parameter(Mandatory = $true)][String]$Path,
        [Parameter(Mandatory = $true)][Hashtable]$Parameters
    )
    # Run the script; it ends with exit, which sets $LASTEXITCODE
    $global:LASTEXITCODE = -999
    $Results = @(& $Path @Parameters)
    [PSCustomObject]@{
        Results  = $Results
        ExitCode = $global:LASTEXITCODE
        Steps    = @($Results | ForEach-Object { $_.Step })
    }
}
