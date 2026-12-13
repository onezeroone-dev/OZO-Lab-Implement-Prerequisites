#Requires -Version 5.1
#Requires -Modules @{ModuleName="OZO";ModuleVersion="1.9.1"},@{ModuleName="OZOLogger";ModuleVersion="1.2.1"}
#Requires -RunAsAdministrator

<#PSScriptInfo
    .VERSION 1.0.0
    .GUID 30ec7a25-92c3-49a3-8a31-304044fb6d2b
    .AUTHOR Andy Lievertz <alievertz@onezeroone.dev>
    .COMPANYNAME One Zero One
    .COPYRIGHT Copyright (C) 2025-2026 Andy Lievertz. Released under the GNU General Public License, version 2 only (GPL-2.0-only).
    .TAGS Hyper-V Lab ActiveDirectory ADK
    .LICENSEURI https://github.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites/blob/main/LICENSE
    .PROJECTURI https://github.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites
    .ICONURI
    .EXTERNALMODULEDEPENDENCIES
    .REQUIREDSCRIPTS
    .EXTERNALSCRIPTDEPENDENCIES
    .RELEASENOTES https://github.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites/blob/main/CHANGELOG.md
    .PRIVATEDATA
#>

<#
    .SYNOPSIS
    Prepares a Hyper-V host for the One Zero One Lab, in one of two modes: -Customization or -Installation.
    .DESCRIPTION
    The ozo-lab-implement-prerequisites script prepares a Windows host for the One Zero One (OZO) Lab. It replaces ozo-ad-lab-implement-customization-prerequisites and ozo-ad-lab-implement-installation-prerequisites. Choose one mode:

    -Customization prepares a host to build the custom ISOs: it enables Hyper-V, adds an account to the Hyper-V Administrators group, installs the Windows ADK Deployment Tools, downloads and extracts the OZO Lab release to C:\ozo-lab, where that account can edit the answer files and build scripts in Builds, downloads the Windows evaluation ISOs and the Linux ISOs, and creates the lab network. Then ozo-lab-customize-isos builds the custom ISOs, which you hand to whoever installs the lab: OZO-AD-Lab-Windows-Client.iso and OZO-AD-Lab-Windows-Server.iso for the Active Directory lab, and OZO-Linux-Lab-AlmaLinux.iso and OZO-Linux-Lab-Debian.iso for the Linux lab. The Windows ISOs contain Microsoft's evaluation software, so hand them only to people building the lab for the same organisation as you, and don't publish them. The account added to the Hyper-V Administrators group is the one running the script. If your desktop is signed in as a different account (for example, a standard user who elevated with separate admin credentials), the script asks which account to add; -Member chooses it in advance.

    -Installation prepares a host to run the lab VMs: it enables Hyper-V, adds an account to the Hyper-V Administrators group, checks for the custom ISOs from the customization step (and warns, without failing, about any that are missing, because you need only the ones for the lab you're building), and creates the lab network. The account added to the Hyper-V Administrators group is the one running the script. If your desktop is signed in as a different account (for example, a standard user who elevated with separate admin credentials), the script asks which account to add; -Member chooses it in advance.

    Every step checks first and changes only what is missing, so you can run the script again at any time. The lab network is the internal switch "OZO Lab NAT" with the host address 172.16.1.1/24 and a NAT for 172.16.1.0/24. A host that already has the older "OZO AD Lab NAT" switch keeps using it. If both switches exist, the script stops and asks you to choose one with -InternalSwitchName.

    Windows Server hosts are supported but untested: on Server, the script installs the Hyper-V role and its management tools with Install-WindowsFeature instead of enabling the client feature. Reports of how it goes are welcome.

    Restarts: enabling Hyper-V needs a restart. The script then skips the lab network, asks whether to restart now, and shows the exact command to run again after the restart. It never restarts without asking, and never asks with -WhatIf. In a PowerShell session started with -NonInteractive, the script asks nothing: it adds the account running it to the Hyper-V Administrators group and leaves the restart to you.

    The script writes one OZOLabPrerequisiteResult object per step to the pipeline, and writes its messages through OZOLogger. It exits with 0 when every prerequisite is satisfied, 3010 when a restart is needed, and 1 when any step failed.
    .PARAMETER Customization
    Prepares this host to build the custom ISOs. You can't use it with -Installation.
    .PARAMETER Installation
    Prepares this host to install and run the lab VMs. You can't use it with -Customization.
    .PARAMETER FeatureName
    Specifies the Windows optional feature to enable. The default is "Microsoft-Hyper-V-All"; on Windows Server, the default is the "Hyper-V" role.
    .PARAMETER InternalIP
    Specifies the host's address on the lab network. The default is "172.16.1.1".
    .PARAMETER InternalSwitchName
    Specifies the name of the internal Hyper-V switch for the lab network. The alias is HyperVSwitch. By default, the script uses "OZO Lab NAT", or an existing "OZO AD Lab NAT" if only that switch exists. A name you give is used exactly, without that fallback.
    .PARAMETER LocalGroup
    Specifies the local group to add the account to, by SID or name. The default is "S-1-5-32-578", the SID of the Hyper-V Administrators group, which works in every Windows language.
    .PARAMETER Member
    Specifies the account to add to the Hyper-V Administrators group, as DOMAIN\user, COMPUTER\user, .\user or a SID. The alias is Account. By default, the script adds the account running it; if your desktop is signed in as a different account, it asks which one to add, and with -WhatIf it shows the -Member command to use.

    The script refuses well-known groups and accounts (SIDs that don't start with S-1-5-21- or S-1-12-1-, such as Everyone and Authenticated Users), the Guest account (RID 501), Domain Users (513), Domain Guests (514), Domain Computers (515) and local groups. It can't tell a domain or Microsoft Entra ID group from a user, so don't give it a group. Microsoft Entra ID accounts (AzureAD\user, or a SID starting S-1-12-1-) are expected to work, but haven't been tested.

    In customization mode, this account is also the operator of the lab folder (see -LabPath). Hyper-V Administrators membership is close to full administrator access to this computer; the summary shows the command to remove it.
    .PARAMETER PrefixLength
    Specifies the prefix length of the lab network. The default is 24.
    .PARAMETER Subnet
    Specifies the lab network's address. The default is "172.16.1.0".
    .PARAMETER OscdimgExePath
    Specifies the path to oscdimg.exe from the Windows ADK Deployment Tools. Customization only. The default is the standard ADK installation path.
    .PARAMETER SimExePath
    Specifies the path to imgmgr.exe (Windows System Image Manager) from the Windows ADK Deployment Tools. Customization only. The default is the standard ADK installation path.
    .PARAMETER WinAdkFileUri
    Specifies the URI of the Windows ADK installer. Customization only. The default is the Windows ADK 10.1.26100 link from Microsoft Learn, "https://go.microsoft.com/fwlink/?linkid=2289980". The script runs the installer only if it has a valid Authenticode signature from Microsoft Corporation and its product name is "Windows Assessment and Deployment Kit".
    .PARAMETER WinAdkPath
    Specifies where to save the Windows ADK installer. Customization only. By default, it is saved in a new temporary folder that only administrators can change, and removed when the script ends. If you give a path, the installer is still downloaded, checked and run from the temporary folder, and a copy is saved at your path for you to keep; the script never reads that copy. The copy is made in the temporary folder, given full control for the operator, Administrators and SYSTEM only, and then moved to your path. If the copy can't be saved, for example because the path is inside a junction or symbolic link, the script only warns.
    .PARAMETER LabPath
    Specifies the folder for the OZO Lab release. Customization only. The alias is OZOADLabPath. The default is "$Env:SystemDrive\ozo-lab".

    Only administrators can change the folder, apart from Builds\Windows Client, Builds\Windows Server, Builds\AlmaLinux and Builds\Debian, where the operator (the account added to the Hyper-V Administrators group) can edit, create and delete files and folders, including with File Explorer's New menu, but can't delete or replace those four folders themselves. The operator can read the rest of the folder, except Mount, which is for administrators only. Files the operator creates can't have their permissions changed, even by the operator.

    An existing folder is kept only if it is complete (apart from the empty Mount folder, which Git doesn't keep and the script creates, and the two Linux folders in Builds, which an earlier version's folder doesn't have and the script only warns about), is owned by Administrators or SYSTEM, blocks inheritance from the folder above it, and gives no permissions beyond these; otherwise the script stops and says why. A folder that only administrators can read, as earlier versions of this script made it, gets the operator's access added.

    The folder has one operator: if it is set up for another account, the script stops and names both accounts. If any account, the operator included, has permissions the script doesn't give, the script stops and shows the icacls command that removes them (for the operator, run the script again afterwards to give back the access it needs); for a local administrator's account, it only warns, because a local administrator can change the folder anyway.

    The script also refuses a folder that is, or holds, a junction or symbolic link, the folders in Builds included; Mount is checked but not searched, because a Windows image left mounted there by an interrupted ISO customization holds junctions of its own.
    .PARAMETER LabZipPath
    Specifies where to save the OZO Lab release archive while it is extracted. Customization only. The alias is OZOADLabZipPath. By default, it is saved in a new temporary folder that only administrators can change. If you give a path, the archive is still downloaded and extracted in the temporary folder, and a copy is saved at your path for you to keep; the script never reads that copy. The copy is made in the temporary folder, given full control for the operator, Administrators and SYSTEM only, and then moved to your path. If the copy can't be saved, for example because the path is inside a junction or symbolic link, the script only warns.
    .PARAMETER LabReleaseUri
    Specifies the GitHub API URI of the OZO Lab release to download. Customization only. The alias is OZOADLabZipUri. The default is the release that this version of the script was tested with.
    .PARAMETER LabReleaseCommit
    Specifies the commit that the OZO Lab release archive must contain, as at least its first 7 hexadecimal digits. Customization only. GitHub names the archive's folder after the commit, and the script refuses an archive from any other commit. The default is the commit of the release this version of the script was tested with; if you change -LabReleaseUri, give the matching commit too.
    .PARAMETER EvaluationISOs
    Specifies the evaluation ISOs to download into the ISO folder under -LabPath, as a hashtable of file names and sources. Customization only. Each source is either a URI or a hashtable with the keys Uri and Sha256; a download whose SHA-256 hash doesn't match is deleted, and an ISO already in the folder whose hash doesn't match fails the step (it isn't deleted). The default downloads the Windows 11 Enterprise and Windows Server 2025 evaluation ISOs (build 26100.1742) and checks their hashes.
    .PARAMETER LinuxISOs
    Specifies the Linux ISOs to download into the ISO folder under -LabPath, as a hashtable of file names and sources. Customization only. Each source is a hashtable with the keys Uri (a URI, or a list of URIs to try in order) and Sha256 (required). Hashes are checked as for -EvaluationISOs. The default downloads the AlmaLinux 10.3 boot ISO as almalinux.iso and the Debian 13.8.0 network installation ISO as debian.iso, the only versions that ozo-lab-customize-isos can customize.
    .PARAMETER CustomISOPaths
    Specifies the custom ISOs to check for. Installation only. The default is all four in the Downloads folder of the account signed in to the desktop: OZO-AD-Lab-Windows-Client.iso and OZO-AD-Lab-Windows-Server.iso for the Active Directory lab, and OZO-Linux-Lab-AlmaLinux.iso and OZO-Linux-Lab-Debian.iso for the Linux lab. With the default, the script only warns about missing ISOs, because you need only the ones for the lab you're building; it also only warns if it can't tell which account is signed in to the desktop, or can't use that account's Downloads folder. If you give paths, an ISO that isn't there fails the step.
    .PARAMETER WhatIf
    Shows what the script would change without changing anything. The checks still run. The script doesn't offer to restart.
    .PARAMETER Confirm
    Prompts you for confirmation before each change.
    .EXAMPLE
    ozo-lab-implement-prerequisites -Customization
    Prepares this host to build the custom ISOs.
    .EXAMPLE
    ozo-lab-implement-prerequisites -Installation
    Prepares this host to install the lab VMs from the custom ISOs in your Downloads folder.
    .EXAMPLE
    ozo-lab-implement-prerequisites -Installation -CustomISOPaths "D:\ISO\OZO-AD-Lab-Windows-Client.iso","D:\ISO\OZO-AD-Lab-Windows-Server.iso"
    Prepares this host with the custom ISOs in D:\ISO.
    .EXAMPLE
    ozo-lab-implement-prerequisites -Installation -Member 'CONTOSO\alice'
    Prepares this host and adds CONTOSO\alice, rather than the account running the script, to the Hyper-V Administrators group.
    .EXAMPLE
    ozo-lab-implement-prerequisites -Customization -WhatIf
    Shows what the customization mode would change, without changing anything.
    .EXAMPLE
    ozo-lab-implement-prerequisites -Installation | Format-Table -Property Step,Status,Message -Wrap
    Prepares the host and shows the outcome of each step.
    .INPUTS
    None. You can't pipe objects to this script.
    .OUTPUTS
    PSCustomObject. One OZOLabPrerequisiteResult object per step, with the properties Step, Status and Message, followed by one for the Summary step. If an unexpected error stops the run, a Failed result for the step Unexpected comes before the Summary. Status is Satisfied (nothing to do; the CustomISOs step also reports this when it only warns about missing ISOs), Changed, RestartRequired, Declined (-WhatIf, or the confirmation was declined), Skipped (an earlier step must finish first) or Failed.
    .LINK
    https://github.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites/blob/main/README.md
    .LINK
    https://onezeroone.dev/ozo-lab-part-ii-customization-prerequisites/
    .LINK
    https://onezeroone.dev/ozo-lab-part-iii-installation-prerequisites/
    .NOTES
    Run this script in an Administrator PowerShell session (Windows PowerShell 5.1 or PowerShell 7) that a person is signed in to, not from a scheduled task or a service. It requires the OZO 1.9.1 and OZOLogger 1.2.1 modules. The customization mode downloads several gigabytes and installs the Windows ADK silently, so you don't see the ADK's licence terms; by running it, you accept them. The evaluation ISOs it downloads are Microsoft evaluation software, under Microsoft's licence terms; the README says where to read both. Only administrators can change the C:\ozo-lab folder; the operator can read all of it except Mount, and edit inside Builds\Windows Client, Builds\Windows Server, Builds\AlmaLinux and Builds\Debian. Run Windows System Image Manager as Administrator, because it writes its catalog next to the WIM, which the operator can only read. Downloads show a progress bar, except in a PowerShell session started with -NonInteractive; the progress isn't logged.

    Copyright (C) 2025-2026 Andy Lievertz. SPDX-License-Identifier: GPL-2.0-only. This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License version 2 as published by the Free Software Foundation. It is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See https://www.gnu.org/licenses/old-licenses/gpl-2.0.html for details.
#>

# Parameters
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact="Medium")]
[OutputType([PSCustomObject])]
Param (
    [Parameter(Mandatory=$true,ParameterSetName="Customization",HelpMessage="Prepares this host to build the custom ISOs.")][Switch]$Customization,
    [Parameter(Mandatory=$true,ParameterSetName="Installation",HelpMessage="Prepares this host to install and run the lab VMs.")][Switch]$Installation,
    [Parameter(Mandatory=$false,HelpMessage="Specifies the Windows optional feature to enable.")][ValidateNotNullOrEmpty()][String]$FeatureName = "Microsoft-Hyper-V-All",
    [Parameter(Mandatory=$false,HelpMessage="Specifies the host's address on the lab network.")][ValidateNotNullOrEmpty()][String]$InternalIP = "172.16.1.1",
    [Parameter(Mandatory=$false,HelpMessage="Specifies the name of the internal Hyper-V switch for the lab network.")][Alias("HyperVSwitch")][ValidateNotNullOrEmpty()][String]$InternalSwitchName = "OZO Lab NAT",
    [Parameter(Mandatory=$false,HelpMessage="Specifies the local group to add the account to, by SID or name.")][ValidateNotNullOrEmpty()][String]$LocalGroup = "S-1-5-32-578",
    [Parameter(Mandatory=$false,HelpMessage="Specifies the account to add to the Hyper-V Administrators group, as DOMAIN\user, COMPUTER\user, .\user or a SID.")][Alias("Account")][ValidateNotNullOrEmpty()][String]$Member,
    [Parameter(Mandatory=$false,HelpMessage="Specifies the prefix length of the lab network.")][ValidateRange(1,32)][Int32]$PrefixLength = 24,
    [Parameter(Mandatory=$false,HelpMessage="Specifies the lab network's address.")][ValidateNotNullOrEmpty()][String]$Subnet = "172.16.1.0",
    [Parameter(Mandatory=$false,ParameterSetName="Customization",HelpMessage="Specifies the path to oscdimg.exe from the Windows ADK Deployment Tools.")][ValidateNotNullOrEmpty()][String]$OscdimgExePath = (Join-Path -Path ${Env:ProgramFiles(x86)} -ChildPath "Windows Kits\10\Assessment and Deployment Kit\Deployment Tools\amd64\Oscdimg\oscdimg.exe"),
    [Parameter(Mandatory=$false,ParameterSetName="Customization",HelpMessage="Specifies the path to imgmgr.exe (Windows System Image Manager) from the Windows ADK Deployment Tools.")][ValidateNotNullOrEmpty()][String]$SimExePath = (Join-Path -Path ${Env:ProgramFiles(x86)} -ChildPath "Windows Kits\10\Assessment and Deployment Kit\Deployment Tools\WSIM\x86\imgmgr.exe"),
    [Parameter(Mandatory=$false,ParameterSetName="Customization",HelpMessage="Specifies the URI of the Windows ADK installer.")][ValidateNotNullOrEmpty()][String]$WinAdkFileUri = "https://go.microsoft.com/fwlink/?linkid=2289980",
    [Parameter(Mandatory=$false,ParameterSetName="Customization",HelpMessage="Specifies where to save the Windows ADK installer.")][String]$WinAdkPath = "",
    [Parameter(Mandatory=$false,ParameterSetName="Customization",HelpMessage="Specifies the folder for the OZO Lab release.")][Alias("OZOADLabPath")][ValidateNotNullOrEmpty()][String]$LabPath = (Join-Path -Path $Env:SystemDrive -ChildPath "ozo-lab"),
    [Parameter(Mandatory=$false,ParameterSetName="Customization",HelpMessage="Specifies where to save the OZO Lab release archive while it is extracted.")][Alias("OZOADLabZipPath")][String]$LabZipPath = "",
    [Parameter(Mandatory=$false,ParameterSetName="Customization",HelpMessage="Specifies the GitHub API URI of the OZO Lab release to download.")][Alias("OZOADLabZipUri")][ValidateNotNullOrEmpty()][String]$LabReleaseUri = "https://api.github.com/repos/onezeroone-dev/OZO-Lab/releases/tags/v2.0.0",
    # RELEASE STEP: pinned to the full commit SHA of the OZO-Lab v2.0.0 tag (git rev-parse v2.0.0^{commit}). For a new OZO-Lab release, update -LabReleaseUri and this SHA together, and the tests that assert them.
    [Parameter(Mandatory=$false,ParameterSetName="Customization",HelpMessage="Specifies the commit that the OZO Lab release archive must contain, as at least its first 7 hexadecimal digits.")][ValidateNotNullOrEmpty()][String]$LabReleaseCommit = "fa926cf2b1cc5788b359ee3642ac100ddc12e09f",
    [Parameter(Mandatory=$false,ParameterSetName="Customization",HelpMessage="Specifies the evaluation ISOs to download into the ISO folder under -LabPath, as a hashtable of file names and sources.")][ValidateNotNull()][Hashtable]$EvaluationISOs = @{
        "microsoft-windows-client-evaluation.iso" = @{
            Uri    = "https://software-static.download.prss.microsoft.com/dbazure/888969d5-f34g-4e03-ac9d-1f9786c66749/26100.1742.240906-0331.ge_release_svc_refresh_CLIENTENTERPRISEEVAL_OEMRET_x64FRE_en-us.iso"
            Sha256 = "755A90D43E826A74B9E1932A34788B898E028272439B777E5593DEE8D53622AE"
        }
        "microsoft-windows-server-evaluation.iso" = @{
            Uri    = "https://software-static.download.prss.microsoft.com/dbazure/888969d5-f34g-4e03-ac9d-1f9786c66749/26100.1742.240906-0331.ge_release_svc_refresh_SERVER_EVAL_x64FRE_en-us.iso"
            Sha256 = "D0EF4502E350E3C6C53C15B1B3020D38A5DED011BF04998E950720AC8579B23D"
        }
    },
    # The Linux ISOs are the exact versions that ozo-lab-customize-isos pins (AlmaLinux 10.3 and Debian 13.8.0); change both scripts together. The first URI works while the version is current and the second once the distribution archives it
    [Parameter(Mandatory=$false,ParameterSetName="Customization",HelpMessage="Specifies the Linux ISOs to download into the ISO folder under -LabPath, as a hashtable of file names and sources.")][ValidateNotNull()][Hashtable]$LinuxISOs = @{
        "almalinux.iso" = @{
            Uri    = @(
                "https://repo.almalinux.org/almalinux/10.3/isos/x86_64/AlmaLinux-10.3-x86_64-boot.iso",
                "https://vault.almalinux.org/10.3/isos/x86_64/AlmaLinux-10.3-x86_64-boot.iso"
            )
            Sha256 = "D842DF0DCA98A3BF79C84CFCCE49505BA7A7F56F03DCB02639B8377410154F4D"
        }
        "debian.iso" = @{
            Uri    = @(
                "https://cdimage.debian.org/cdimage/release/13.8.0/amd64/iso-cd/debian-13.8.0-amd64-netinst.iso",
                "https://cdimage.debian.org/cdimage/archive/13.8.0/amd64/iso-cd/debian-13.8.0-amd64-netinst.iso"
            )
            Sha256 = "3770C7A54890F7574A68A8B402E553806A81D6BCCFB379554CAAD3A9A857931E"
        }
    },
    [Parameter(Mandatory=$false,ParameterSetName="Installation",HelpMessage="Specifies the custom ISOs to check for.")][ValidateNotNullOrEmpty()][String[]]$CustomISOPaths = @(
        (Join-Path -Path $Env:UserProfile -ChildPath "Downloads\OZO-AD-Lab-Windows-Client.iso"),
        (Join-Path -Path $Env:UserProfile -ChildPath "Downloads\OZO-AD-Lab-Windows-Server.iso"),
        (Join-Path -Path $Env:UserProfile -ChildPath "Downloads\OZO-Linux-Lab-AlmaLinux.iso"),
        (Join-Path -Path $Env:UserProfile -ChildPath "Downloads\OZO-Linux-Lab-Debian.iso")
    )
)
# Use strict mode to catch uninitialized variables and missing properties
Set-StrictMode -Version Latest

# FUNCTIONS
# Copy-OZOLabStream function
Function Copy-OZOLabStream {
    <#
        .SYNOPSIS
        Copies a download stream to a file stream, showing a throttled progress bar when asked.
        .DESCRIPTION
        Copies InputStream to OutputStream in 1 MB blocks. With -ShowProgress, it updates a Write-Progress bar at most twice a second, and completes it at the end; without it, it writes no progress at all. Progress is never logged.
        .PARAMETER InputStream
        Specifies the stream to read.
        .PARAMETER OutputStream
        Specifies the stream to write.
        .PARAMETER Length
        Specifies the expected length in bytes, or -1 when the server didn't send one.
        .PARAMETER Activity
        Specifies the progress bar's activity text.
        .PARAMETER ShowProgress
        Shows the progress bar.
        .EXAMPLE
        Copy-OZOLabStream -InputStream $In -OutputStream $Out -Length 1048576 -Activity "Downloading x.iso" -ShowProgress
        Copies the stream and shows its progress.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([Int64])]
    Param (
        [Parameter(Mandatory=$true)][System.IO.Stream]$InputStream,
        [Parameter(Mandatory=$true)][System.IO.Stream]$OutputStream,
        [Parameter(Mandatory=$false)][Int64]$Length = -1,
        [Parameter(Mandatory=$false)][String]$Activity = "Downloading",
        [Parameter(Mandatory=$false)][Switch]$ShowProgress
    )
    # Show the progress bar here even though the script hides Invoke-RestMethod's own (MAIN), and never show it without -ShowProgress
    $ProgressPreference = "SilentlyContinue"
    # Determine if progress is wanted
    If ($ShowProgress -eq $true) {
        # Progress is wanted; show it in this function only
        $ProgressPreference = "Continue"
    }
    # Set up the buffer, the byte count and the clock that throttles the progress bar
    [Byte[]] $Buffer = New-Object -TypeName Byte[] -ArgumentList 1048576
    [Int64] $Total = 0
    $Clock = [System.Diagnostics.Stopwatch]::StartNew()
    [Int64] $Shown = -1000
    # Read and write until the input stream ends
    While (($Read = $InputStream.Read($Buffer,0,$Buffer.Length)) -gt 0) {
        $OutputStream.Write($Buffer,0,$Read)
        $Total += $Read
        # Determine if progress is wanted and half a second has passed since the last update; updating on every block slows the download
        If ($ShowProgress -eq $true -And ($Clock.ElapsedMilliseconds - $Shown) -ge 500) {
            # Update the progress bar
            $Shown = $Clock.ElapsedMilliseconds
            # Determine if the length is known
            If ($Length -gt 0) {
                # Length is known; show the percentage
                Write-Progress -Activity $Activity -Status ("{0:N0} of {1:N0} MB" -f [Math]::Floor($Total / 1MB),[Math]::Ceiling($Length / 1MB)) -PercentComplete ([Math]::Min(100,[Int32](($Total * 100) / $Length)))
            } Else {
                # Length is unknown; show the bytes so far
                Write-Progress -Activity $Activity -Status ("{0:N0} MB" -f [Math]::Floor($Total / 1MB))
            }
        }
    }
    # Determine if progress is wanted
    If ($ShowProgress -eq $true) {
        # Complete the progress bar
        Write-Progress -Activity $Activity -Completed
    }
    # Return the number of bytes copied
    return $Total
}

# New-OZOLabHttpClient function
Function New-OZOLabHttpClient {
    <#
        .SYNOPSIS
        Creates the HttpClient that Save-OZOLabDownload uses.
        .DESCRIPTION
        The client doesn't follow redirects itself, so Save-OZOLabDownload can check that every hop is https. It has no timeout, because an evaluation ISO takes a long time, and sends a generic User-Agent, which the GitHub API needs.
        .EXAMPLE
        $Client = New-OZOLabHttpClient
        Creates the client.
    #>

    # Parameters
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an object in memory; changes nothing.')]
    [CmdletBinding()]
    [OutputType("System.Net.Http.HttpClient")]
    Param ()
    # Load System.Net.Http, which Windows PowerShell 5.1 doesn't load by default, and create the handler without automatic redirects
    Add-Type -AssemblyName System.Net.Http -ErrorAction Stop
    $Handler = New-Object -TypeName System.Net.Http.HttpClientHandler
    $Handler.AllowAutoRedirect = $false
    # Create the client; disposing it disposes the handler
    $Client = New-Object -TypeName System.Net.Http.HttpClient -ArgumentList $Handler,$true
    $Client.Timeout = [System.Threading.Timeout]::InfiniteTimeSpan
    $Client.DefaultRequestHeaders.UserAgent.ParseAdd("ozo-lab-implement-prerequisites/1.0.0")
    # Return the client without unrolling it
    return $Client
}

# Save-OZOLabDownload function
Function Save-OZOLabDownload {
    <#
        .SYNOPSIS
        Downloads a URI to a file, streaming it, with an optional progress bar.
        .DESCRIPTION
        Replaces Invoke-WebRequest -OutFile, whose own progress bar makes large downloads very slow in Windows PowerShell 5.1. It follows up to 10 redirects, and refuses any address, the first or a redirect, that isn't https. It sends a generic User-Agent (the GitHub API refuses requests without one), throws on an HTTP error, and replaces any file at OutFile.
        .PARAMETER Uri
        Specifies the URI to download.
        .PARAMETER OutFile
        Specifies the full path of the file to write.
        .PARAMETER Activity
        Specifies the progress bar's activity text.
        .PARAMETER ShowProgress
        Shows the progress bar.
        .EXAMPLE
        Save-OZOLabDownload -Uri "https://example.com/x.iso" -OutFile "C:\Temp\x.iso.partial" -ShowProgress
        Downloads the file and shows its progress.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([Void])]
    Param (
        [Parameter(Mandatory=$true)][ValidateNotNullOrEmpty()][String]$Uri,
        [Parameter(Mandatory=$true)][ValidateNotNullOrEmpty()][String]$OutFile,
        [Parameter(Mandatory=$false)][String]$Activity = "Downloading",
        [Parameter(Mandatory=$false)][Switch]$ShowProgress
    )
    # Load System.Net.Http, which Windows PowerShell 5.1 doesn't load by default
    Add-Type -AssemblyName System.Net.Http -ErrorAction Stop
    # Create the client, which doesn't follow redirects itself, so each hop can be checked for https
    $Client = New-OZOLabHttpClient
    $Response = $null
    $InputStream = $null
    $OutputStream = $null
    # Try to download; the finally block releases the connection and the file
    Try {
        # Follow at most 10 redirects by hand; every hop, the first included, must be https (PaulBlart F5)
        [Uri] $Next = New-Object -TypeName System.Uri -ArgumentList $Uri
        # Iterate over the hops until one isn't a redirect
        For ([Int32] $Hop = 0; $true; $Hop++) {
            # Determine if this hop isn't https
            If ($Next.IsAbsoluteUri -eq $false -Or $Next.Scheme -ne "https") {
                # Hop isn't https; throw
                throw ("Refusing to download from '" + $Next.OriginalString + "', because it isn't an https address.")
            }
            # Read the headers first, so the body streams instead of loading into memory
            $Response = $Client.GetAsync($Next,[System.Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
            [Int32] $Status = [Int32]$Response.StatusCode
            # Determine if the response isn't a redirect with a location; then it is the download
            If (@(301,302,303,307,308) -notcontains $Status -Or $null -eq $Response.Headers.Location) { break }
            # Determine if there were too many redirects
            If ($Hop -ge 10) {
                # Too many redirects; throw
                throw ("Too many redirects downloading '" + $Uri + "'.")
            }
            # Set the location that the redirect gives
            [Uri] $Location = $Response.Headers.Location
            # Determine if the location is relative; resolve it against this hop
            If ($Location.IsAbsoluteUri -eq $false) { $Location = New-Object -TypeName System.Uri -ArgumentList $Next,$Location }
            # Release the redirect response and follow the location
            $Next = $Location
            $Response.Dispose()
            $Response = $null
        }
        # Throw if the server returned an HTTP error
        $null = $Response.EnsureSuccessStatusCode()
        # Set the length, or -1 when the server didn't send one
        [Int64] $Length = -1
        # Determine if the server sent a length
        If ($null -ne $Response.Content.Headers.ContentLength) {
            # Length is known
            $Length = [Int64]$Response.Content.Headers.ContentLength
        }
        # Open the streams and copy
        $InputStream = $Response.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
        $OutputStream = New-Object -TypeName System.IO.FileStream -ArgumentList $OutFile,([System.IO.FileMode]::Create),([System.IO.FileAccess]::Write),([System.IO.FileShare]::None)
        $null = Copy-OZOLabStream -InputStream $InputStream -OutputStream $OutputStream -Length $Length -Activity $Activity -ShowProgress:$ShowProgress
        # Success
    } Finally {
        # Iterate over the file, the stream, the response and the client; release each
        ForEach ($Disposable in @($OutputStream,$InputStream,$Response,$Client)) {
            # Determine if there is something to release
            If ($null -ne $Disposable) { $Disposable.Dispose() }
        }
    }
}

# CLASSES
# OZOLabPrerequisites class
Class OZOLabPrerequisites {
    # PROPERTIES: Hidden Booleans
    Hidden [Boolean] $CustomISOPathsBound = $false
    Hidden [Boolean] $CustomISOsUnchecked = $false
    Hidden [Boolean] $FeatureNameBound = $false
    Hidden [Boolean] $LabPathBound = $false
    Hidden [Boolean] $MemberBound = $false
    Hidden [Boolean] $NonInteractive = $false
    Hidden [Boolean] $TargetIsCurrent = $true
    Hidden [Boolean] $SwitchNameBound = $false
    Hidden [Boolean] $WhatIfMode = $false
    # Hyper-V Administrators membership is close to admin-equivalent; it stays on by default, with a warning and the removal command
    Hidden [Boolean] $JoinLocalGroup = $true
    # PROPERTIES: Hidden Int32s
    Hidden [Int32] $AdkTimeoutMinutes = 30
    # PROPERTIES: Hidden PSCmdlets
    Hidden [System.Management.Automation.PSCmdlet] $Cmdlet = $null
    # PROPERTIES: Hidden PSCustomObjects
    Hidden [PSCustomObject] $ozoLogger = $null
    # PROPERTIES: Hidden Hashtables
    Hidden [Hashtable] $Settings = $null
    # PROPERTIES: Hidden Strings
    Hidden [String] $AdkLearnURL = "https://learn.microsoft.com/windows-hardware/get-started/adk-install"
    Hidden [String] $CurrentUserName = $null
    Hidden [String] $CurrentUserSid = $null
    Hidden [String] $DesktopName = ""
    Hidden [String] $DesktopSid = ""
    Hidden [String] $DownloadsName = "your Downloads folder"
    Hidden [String] $GroupRemovalCommand = ""
    Hidden [String] $TargetName = $null
    Hidden [String] $TargetSid = $null
    Hidden [String] $DefaultSwitchName = "OZO Lab NAT"
    Hidden [String] $LegacySwitchName = "OZO AD Lab NAT"
    Hidden [String] $RerunCommand = $null
    Hidden [String] $TempDirectory = $null
    # PROPERTIES: Hidden String Lists
    Hidden [System.Collections.Generic.List[String]] $MissingISOLabs = @()
    # PROPERTIES: Booleans
    [Boolean] $RestartPending = $false
    # PROPERTIES: Int32s
    [Int32] $ExitCode = 0
    # PROPERTIES: Strings
    [String] $Mode = $null
    # PROPERTIES: PSCustomObject Lists
    [System.Collections.Generic.List[PSCustomObject]] $Results = @()
    # METHODS: Constructor method
    OZOLabPrerequisites([String]$Mode,[Hashtable]$Settings,[String[]]$BoundNames,[System.Management.Automation.PSCmdlet]$Cmdlet,[Boolean]$WhatIfMode,[Boolean]$NonInteractive,[String]$RerunCommand) {
        # Set properties
        $this.Mode            = $Mode
        $this.Settings        = $Settings
        $this.Cmdlet          = $Cmdlet
        $this.WhatIfMode      = $WhatIfMode
        $this.NonInteractive  = $NonInteractive
        $this.MemberBound     = ($BoundNames -contains "Member")
        $this.RerunCommand    = $RerunCommand
        $this.LabPathBound    = ($BoundNames -contains "LabPath")
        $this.CustomISOPathsBound = ($BoundNames -contains "CustomISOPaths")
        $this.FeatureNameBound = ($BoundNames -contains "FeatureName")
        $this.SwitchNameBound = ($BoundNames -contains "InternalSwitchName")
        $this.CurrentUserSid  = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        $this.CurrentUserName = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
        $this.TargetSid       = $this.CurrentUserSid
        $this.TargetName      = $this.CurrentUserName
    }
    # METHODS: Run method
    [Void] Run() {
        # Create a logger object and log a process start message
        $this.ozoLogger = (New-OZOLogger)
        $this.ozoLogger.Write(("Process starting (" + $this.Mode + " mode)."),"Information")
        # Try to run the steps; the finally block removes the temporary folder, which only this run created
        Try {
            # Determine if the environment validates
            If ($this.ValidateEnvironment() -eq $true) {
                # Environment validates; run the shared steps
                $this.StepFeature()
                $this.StepLocalGroup()
                # Determine if the mode is Customization
                If ($this.Mode -eq "Customization") {
                    # Mode is Customization; run the downloads first, so any restart comes last
                    $this.StepAdk()
                    $this.StepLabResources()
                    $this.StepISOs("EvaluationISOs",$this.Settings.EvaluationISOs,"evaluation ISO",$false)
                    $this.StepISOs("LinuxISOs",$this.Settings.LinuxISOs,"Linux ISO",$true)
                } Else {
                    # Mode is Installation; check the hand-over ISOs
                    $this.StepCustomISOs()
                }
                # Run the network step, which needs Hyper-V to be running
                $this.StepNetwork()
                # Warn about restarts that Windows itself reports
                $this.TestOtherPendingRestart()
            }
            # Determine if a restart is pending
            If ($this.RestartPending -eq $true) {
                # Restart is pending; offer to restart
                $this.OfferRestart()
            }
            # Add the summary
            $this.AddSummary()
            # Success
        } Catch {
            # Failure; set exit code 1 first, so it stands even if recording the error fails
            $this.ExitCode = 1
            # Try to record the unexpected error as a failed step and write the summary
            Try {
                $this.AddResult("Unexpected","Failed",("Unexpected error (" + $_.Exception.Message + "). Run this script again; if the error repeats, report it with this message."))
                # Determine if the summary isn't written yet
                If ([String]::IsNullOrEmpty($this.GetStatus("Summary")) -eq $true) {
                    # Summary isn't written; add it
                    $this.AddSummary()
                }
                # Success
            } Catch {
                # Failure; the exit code is already 1, so report it on the error stream only
                Write-Error -Message ("Unable to record an unexpected error (" + $_.Exception.Message + ").") -ErrorAction Continue
            }
        } Finally {
            # Remove the temporary folder
            $this.RemoveTempDirectory()
        }
        # Determine if an unexpected error hasn't already set exit code 1
        If ($this.ExitCode -ne 1) {
            # No unexpected error; set the exit code from the results
            $this.ExitCode = [OZOLabPrerequisites]::GetExitCode($this.Results)
        }
        # Log a process complete message
        $this.ozoLogger.Write("Process complete.","Information")
    }
    # METHODS: AddResult method
    Hidden [Void] AddResult([String]$Step,[String]$Status,[String]$Message) {
        # Set the log level from the status
        [String] $Level = "Information"
        # Determine if the status is Failed
        If ($Status -eq "Failed") {
            # Status is Failed; use the Error level
            $Level = "Error"
        # ElseIf determine if the status is RestartRequired
        } ElseIf ($Status -eq "RestartRequired") {
            # Status is RestartRequired; use the Warning level
            $Level = "Warning"
        }
        # Log and record the result
        $this.ozoLogger.Write(($Step + ": " + $Status + ". " + $Message),$Level)
        $this.Results.Add([PSCustomObject]@{
            PSTypeName = "OZOLabPrerequisiteResult"
            Step       = $Step
            Status     = $Status
            Message    = $Message
        })
    }
    # METHODS: GetStatus method
    Hidden [String] GetStatus([String]$Step) {
        # Iterate over the results to find the step's status
        ForEach ($Result in $this.Results) {
            # Determine if this is the step
            If ($Result.Step -eq $Step) {
                # Step found; return its status
                return $Result.Status
            }
        }
        # Step hasn't run; return an empty string
        return ""
    }
    # METHODS: ValidateEnvironment method
    Hidden [Boolean] ValidateEnvironment() {
        # Determine if the session is not user-interactive; the restart prompt needs a person
        If ((Get-OZOUserInteractive) -eq $false) {
            # Session is not user-interactive; record the failure and return false
            $this.AddResult("Environment","Failed","Run this script in a user-interactive session.")
            return $false
        }
        # Determine if an account was given; resolve it once, before any step changes anything
        If ($this.MemberBound -eq $true) {
            # Account given; resolve it to a SID
            $Account = [OZOLabPrerequisites]::ResolveAccount([String]$this.Settings.Member,$Env:COMPUTERNAME)
            # Determine if the account can't be used
            If ([String]::IsNullOrEmpty($Account.Error) -eq $false) {
                # Account can't be used; record the failure and return false
                $this.AddResult("Environment","Failed",$Account.Error)
                return $false
            }
            # Account can be used; make it the target
            $this.TargetSid = $Account.Sid
            $this.TargetName = $Account.Name
            $this.TargetIsCurrent = ($Account.Sid -eq $this.CurrentUserSid)
        } Else {
            # No account given; find the desktop account, in case an administrator elevated for a standard user (over the shoulder)
            [String[]] $DesktopSids = $this.GetDesktopSids()
            # Determine if File Explorer runs as more than one account in this session; then the desktop account is unknown, so refuse (the human, 2026-12-07, PaulBlart F3)
            If ($DesktopSids.Count -gt 1) {
                # Several accounts; record the failure naming each, and return false
                $this.AddResult("Environment","Failed",("File Explorer runs as more than one account in this session (" + (@($DesktopSids | ForEach-Object { [OZOLabPrerequisites]::GetAccountName($_) + " (" + $_ + ")" }) -join " and ") + "), so the script can't tell which account is signed in to the desktop. Close the File Explorer windows of every account but yours, or sign out and back in, and run this script again; or name the account with -Member."))
                return $false
            }
            [String] $Desktop = ""
            # Determine if one desktop account was found
            If ($DesktopSids.Count -eq 1) { $Desktop = $DesktopSids[0] }
            # Determine if the desktop account differs from the account running the script
            If ([String]::IsNullOrEmpty($Desktop) -eq $false -And $Desktop -ne $this.CurrentUserSid) {
                # Desktop account differs; keep it, to offer it in the LocalGroup step
                $this.DesktopSid = $Desktop
                $this.DesktopName = [OZOLabPrerequisites]::GetAccountName($Desktop)
            }
        }
        # Environment validates; record it and return true
        $this.AddResult("Environment","Satisfied","Interactive Administrator session.")
        return $true
    }
    # METHODS: TestSidFormat static method
    static [Boolean] TestSidFormat([String]$Sid) {
        # Return whether the text is a SID made only of S-1- and digits and hyphens
        return ($Sid -match '^S-1-[0-9-]+$')
    }
    # METHODS: GetDesktopSids method
    Hidden [String[]] GetDesktopSids() {
        # Set up the list of SIDs
        [System.Collections.Generic.List[String]] $Sids = @()
        # Try to read the owner SIDs of the Windows File Explorer processes in this session; only $Env:SystemRoot\explorer.exe counts, so a program named explorer.exe elsewhere can't pose as the desktop; never guess the desktop account
        Try {
            # Get this session's explorer.exe processes
            [Int32] $SessionId = [System.Diagnostics.Process]::GetCurrentProcess().SessionId
            [String] $ExplorerPath = (Join-Path -Path $Env:SystemRoot -ChildPath "explorer.exe")
            # Iterate over them
            ForEach ($Explorer in @(Get-CimInstance -ClassName Win32_Process -Filter ("Name='explorer.exe' AND SessionId=" + $SessionId) -ErrorAction Stop)) {
                # Determine if the process isn't Windows' own explorer.exe; skip it
                If ([String]::IsNullOrEmpty([String]$Explorer.ExecutablePath) -eq $true -Or [String]::Equals([String]$Explorer.ExecutablePath,$ExplorerPath,[System.StringComparison]::OrdinalIgnoreCase) -eq $false) { continue }
                # Read the process's owner; turn off -WhatIf and -Confirm, because this changes nothing and -WhatIf must find the same account as a real run
                $Owner = Invoke-CimMethod -InputObject $Explorer -MethodName GetOwnerSid -WhatIf:$false -Confirm:$false -ErrorAction Stop
                # Determine if the owner couldn't be read; then the desktop account is unknown
                If ($null -eq $Owner -Or [Int32]$Owner.ReturnValue -ne 0 -Or [OZOLabPrerequisites]::TestSidFormat([String]$Owner.Sid) -eq $false) {
                    # Owner couldn't be read; return no SIDs
                    return [String[]]@()
                }
                # Determine if this owner is new; keep each owner once
                If ($Sids -notcontains [String]$Owner.Sid) { $Sids.Add([String]$Owner.Sid) }
            }
            # Success
        } Catch {
            # Failure; the desktop account is unknown
            return [String[]]@()
        }
        # Return the owners
        return $Sids.ToArray()
    }
    # METHODS: ResolveAccount static method
    static [PSCustomObject] ResolveAccount([String]$Account,[String]$ComputerName) {
        # Set up the result; the error names the forms that work
        $Result = [PSCustomObject]@{ Sid = ""; Name = ""; Error = "" }
        [String] $NotFound = "Unable to find the account '" + $Account + "'. Use DOMAIN\user, COMPUTER\user or a SID."
        [String] $Text = $Account.Trim()
        # Determine if the account is given as .\user; the account lookup doesn't accept .\, so use the computer name
        If ($Text.StartsWith(".\")) {
            # Account is given as .\user; use the computer name
            $Text = $ComputerName + "\" + $Text.Substring(2)
        }
        # Try to resolve the account to its SID and full name
        Try {
            # Determine if the account is given as a SID
            If ($Text -match '^S-1-') {
                # Account is a SID; check it before looking up its name
                $Sid = New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList $Text
                [String] $Refusal = [OZOLabPrerequisites]::TestAllowedSid($Sid.Value,$Account) + [OZOLabPrerequisites]::TestLocalGroup($Sid.Value,$Account)
                # Determine if the SID is refused
                If ([String]::IsNullOrEmpty($Refusal) -eq $false) {
                    # SID is refused; return the reason
                    $Result.Error = $Refusal
                    return $Result
                }
                # SID is allowed; set the SID and look up its name
                $Result.Sid = $Sid.Value
                $Result.Name = $Sid.Translate([System.Security.Principal.NTAccount]).Value
            } Else {
                # Account is a name; look up its SID, then its full name
                $Sid = (New-Object -TypeName System.Security.Principal.NTAccount -ArgumentList $Text).Translate([System.Security.Principal.SecurityIdentifier])
                [String] $Refusal = [OZOLabPrerequisites]::TestAllowedSid($Sid.Value,$Account)
                # Determine if the SID is allowed; then check that it isn't a local group
                If ([String]::IsNullOrEmpty($Refusal) -eq $true) {
                    # SID is allowed; check that it isn't a local group
                    $Refusal = [OZOLabPrerequisites]::TestLocalGroup($Sid.Value,$Account)
                }
                # Determine if the account is refused
                If ([String]::IsNullOrEmpty($Refusal) -eq $false) {
                    # Account is refused; return the reason
                    $Result.Error = $Refusal
                    return $Result
                }
                # Account is allowed; set the SID and full name
                $Result.Sid = $Sid.Value
                $Result.Name = $Sid.Translate([System.Security.Principal.NTAccount]).Value
            }
            # Success
        } Catch {
            # Failure; the account wasn't found
            $Result.Sid = ""
            $Result.Name = ""
            $Result.Error = $NotFound
        }
        # Return
        return $Result
    }
    # METHODS: TestAllowedSid static method
    static [String] TestAllowedSid([String]$Sid,[String]$Account) {
        # Set the refusal; only domain or local accounts (S-1-5-21-) and Microsoft Entra ID accounts (S-1-12-1-) are allowed
        [String] $Refusal = "'" + $Account + "' (" + $Sid + ") isn't a single user account that can be added; well-known groups such as Everyone, the Guest account, Domain Users, Domain Guests and Domain Computers are refused. Use DOMAIN\user, COMPUTER\user or a SID."
        # Determine if the SID isn't a domain, local or Microsoft Entra ID account
        If ($Sid -notmatch '^S-1-5-21-' -And $Sid -notmatch '^S-1-12-1-') {
            # SID is a well-known account or group; return the refusal
            return $Refusal
        }
        # Determine if the SID is Guest (501), Domain Users (513), Domain Guests (514) or Domain Computers (515)
        If ($Sid -match '^S-1-5-21-.*-(501|513|514|515)$') {
            # SID is a refused account or group; return the refusal
            return $Refusal
        }
        # SID is allowed; return an empty string
        return ""
    }
    # METHODS: TestLocalGroup static method
    static [String] TestLocalGroup([String]$Sid,[String]$Account) {
        # Determine if the SID is a local user
        If ($null -ne (Get-LocalUser -SID $Sid -ErrorAction SilentlyContinue)) {
            # SID is a local user; return an empty string
            return ""
        }
        # Determine if the SID is a local group
        If ($null -ne (Get-LocalGroup -SID $Sid -ErrorAction SilentlyContinue)) {
            # SID is a local group; return the refusal
            return ("'" + $Account + "' (" + $Sid + ") is a local group, not a user account. Use DOMAIN\user, COMPUTER\user or a SID.")
        }
        # SID is neither; return an empty string, because domain and Microsoft Entra ID groups can't be detected here
        return ""
    }
    # METHODS: GetAccountName static method
    static [String] GetAccountName([String]$Sid) {
        # Try to translate the SID to an account name
        Try {
            # Success; return the account name
            return (New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList $Sid).Translate([System.Security.Principal.NTAccount]).Value
        } Catch {
            # Failure; return the SID itself
            return $Sid
        }
    }
    # METHODS: GetRemovalCommand static method
    static [String] GetRemovalCommand([String]$GroupSid,[String]$AccountName,[String]$AccountSid) {
        # Set the member to the account name
        [String] $MemberText = $AccountName
        # Determine if the name won't round-trip: a Microsoft Entra ID account, or an account whose name couldn't be found
        If ($AccountSid -match '^S-1-12-1-' -Or [String]::IsNullOrEmpty($AccountName) -eq $true -Or $AccountName -eq $AccountSid) {
            # Name won't round-trip; use the SID
            $MemberText = $AccountSid
        }
        # Return the removal command
        return ("Remove-LocalGroupMember -SID " + $GroupSid + " -Member " + [OZOLabPrerequisites]::QuoteArgument($MemberText))
    }
    # METHODS: StepFeature method
    Hidden [Void] StepFeature() {
        # Set the step name
        [String] $Step = "Feature"
        # Try to read the Windows edition; ProductType 2 is a domain controller and 3 is a server, which use the Hyper-V role instead of the client feature
        Try {
            $OperatingSystem = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
            # Success
        } Catch {
            # Failure; record it and return
            $this.AddResult($Step,"Failed",("Unable to read the Windows edition (" + $_.Exception.Message + ")."))
            return
        }
        # Determine if this is a Windows Server edition
        If ([Int32]$OperatingSystem.ProductType -ne 1) {
            # Windows Server; run the server role step and return
            $this.StepServerFeature()
            return
        }
        # Windows client edition; set the feature name
        [String] $Name = $this.Settings.FeatureName
        # Try to read the feature state; State is the only reliable field, because RestartRequired reads "Possible" even while Hyper-V is enabled
        Try {
            $Feature = Get-WindowsOptionalFeature -Online -FeatureName $Name -ErrorAction Stop
            # Success
        } Catch {
            # Failure; record it and return
            $this.AddResult($Step,"Failed",("Unable to read the " + $Name + " feature (" + $_.Exception.Message + ")."))
            return
        }
        # Determine if the feature is missing
        If ($null -eq $Feature) {
            # Feature is missing; Get-WindowsOptionalFeature returns nothing, without an error, for a feature this edition doesn't have (Microsoft-Hyper-V-All doesn't exist on Windows Server)
            $this.AddResult($Step,"Failed",("The " + $Name + " feature wasn't found on this edition of Windows. Hyper-V needs Windows 10 or 11 Pro, Enterprise or Education, or Windows Server."))
            return
        }
        # Switch on the feature state to enable the feature or report it
        Switch ([String]$Feature.State) {
            "Enabled" {
                # State is Enabled; record it as satisfied
                $this.AddResult($Step,"Satisfied",($Name + " is enabled."))
            }
            "EnablePending" {
                # State is EnablePending; the feature waits for a restart
                $this.RestartPending = $true
                $this.AddResult($Step,"RestartRequired",($Name + " is enabled and waiting for a restart."))
            }
            "Superseded" {
                # State is Superseded; a newer feature replaces it, so it can't be enabled
                $this.AddResult($Step,"Failed",($Name + " is superseded on this edition of Windows, so it can't be enabled."))
            }
            {$_ -eq "Disabled" -Or $_ -eq "DisabledWithPayloadRemoved" -Or $_ -eq "PartiallyInstalled"} {
                # State is Disabled, DisabledWithPayloadRemoved or PartiallyInstalled; enabling it with -All completes it
                # Determine if ShouldProcess confirms enabling the feature
                If ($this.Cmdlet.ShouldProcess($Name,"Enable Windows optional feature")) {
                    # Try to enable the feature without restarting
                    Try {
                        $Enabled = Enable-WindowsOptionalFeature -Online -FeatureName $Name -All -NoRestart -ErrorAction Stop
                        # Determine if the feature needs a restart
                        If ($null -ne $Enabled -And [Boolean]$Enabled.RestartNeeded -eq $true) {
                            # Feature needs a restart; record it
                            $this.RestartPending = $true
                            $this.AddResult($Step,"RestartRequired",("Enabled " + $Name + "; a restart is needed to finish."))
                        } Else {
                            # Feature is ready; record the change
                            $this.AddResult($Step,"Changed",("Enabled " + $Name + "."))
                        }
                        # Success
                    } Catch {
                        # Failure; advise enabling it manually
                        [String] $Advice = " Enable it manually, restart, and run this script again."
                        # Determine if Windows servicing has a restart pending; DISM refuses new changes then (0x800f082f)
                        If ($this.TestPendingRestartKey() -eq $true) {
                            # Restart is pending; advise restarting first
                            $Advice = " Windows has a restart pending from other updates: restart first, then run this script again."
                        }
                        # Record the failure
                        $this.AddResult($Step,"Failed",("Unable to enable " + $Name + " (" + $_.Exception.Message + ")." + $Advice))
                    }
                } Else {
                    # ShouldProcess does not confirm
                    $this.AddResult($Step,"Declined",("Would enable " + $Name + "."))
                }
            }
            default {
                # State is unexpected; record the failure
                $this.AddResult($Step,"Failed",($Name + " is in the unexpected state '" + [String]$Feature.State + "'."))
            }
        }
    }
    # METHODS: StepServerFeature method
    Hidden [Void] StepServerFeature() {
        # Set the step name and role name; on Windows Server the role is Hyper-V, unless -FeatureName was given
        [String] $Step = "Feature"
        [String] $Name = "Hyper-V"
        # Determine if -FeatureName was given
        If ($this.FeatureNameBound -eq $true) {
            # -FeatureName was given; use it
            $Name = $this.Settings.FeatureName
        }
        # Try to read the role; Get-WindowsFeature -Name treats the name as a wildcard pattern, so keep only the exact name
        Try {
            $Feature = @(Get-WindowsFeature -Name $Name -ErrorAction Stop | Where-Object { [String]$_.Name -eq $Name })
            # Success
        } Catch {
            # Failure; record it and return
            $this.AddResult($Step,"Failed",("Unable to read the " + $Name + " role (" + $_.Exception.Message + ")."))
            return
        }
        # Determine if the role is missing
        If ($Feature.Count -eq 0) {
            # Role is missing; record the failure and return
            $this.AddResult($Step,"Failed",("The " + $Name + " role wasn't found on this edition of Windows Server."))
            return
        }
        # Switch on the install state to install the role or report it
        Switch ([String]$Feature[0].InstallState) {
            "Installed" {
                # State is Installed; record it as satisfied
                $this.AddResult($Step,"Satisfied",("The " + $Name + " role is installed."))
            }
            "InstallPending" {
                # State is InstallPending; the role waits for a restart
                $this.RestartPending = $true
                $this.AddResult($Step,"RestartRequired",("The " + $Name + " role is installed and waiting for a restart."))
            }
            {$_ -eq "Available" -Or $_ -eq "Removed"} {
                # State is Available or Removed; the role is not installed
                # Determine if ShouldProcess confirms installing the role, without an automatic restart
                If ($this.Cmdlet.ShouldProcess($Name,"Install Windows Server role with its management tools")) {
                    # Try to install the role with its management tools
                    Try {
                        $Installed = Install-WindowsFeature -Name $Name -IncludeManagementTools -ErrorAction Stop
                        # Determine if the installation failed
                        If ($null -eq $Installed -Or [Boolean]$Installed.Success -eq $false) {
                            # Installation failed; record the failure with any exit code
                            [String] $Code = ""
                            # Determine if there is a result; add its exit code
                            If ($null -ne $Installed) { $Code = " (exit code " + [String]$Installed.ExitCode + ")" }
                            $this.AddResult($Step,"Failed",("Unable to install the " + $Name + " role" + $Code + ". Install it with Server Manager, restart, and run this script again."))
                        # ElseIf determine if the role needs a restart
                        } ElseIf ([String]$Installed.RestartNeeded -eq "Yes") {
                            # Role needs a restart; record it
                            $this.RestartPending = $true
                            $this.AddResult($Step,"RestartRequired",("Installed the " + $Name + " role; a restart is needed to finish."))
                        } Else {
                            # Role is ready; record the change
                            $this.AddResult($Step,"Changed",("Installed the " + $Name + " role."))
                        }
                        # Success
                    } Catch {
                        # Failure; record it
                        $this.AddResult($Step,"Failed",("Unable to install the " + $Name + " role (" + $_.Exception.Message + "). Install it with Server Manager, restart, and run this script again."))
                    }
                } Else {
                    # ShouldProcess does not confirm
                    $this.AddResult($Step,"Declined",("Would install the " + $Name + " role."))
                }
            }
            default {
                # State is unexpected; record the failure
                $this.AddResult($Step,"Failed",("The " + $Name + " role is in the unexpected state '" + [String]$Feature[0].InstallState + "'."))
            }
        }
    }
    # METHODS: StepLocalGroup method
    Hidden [Void] StepLocalGroup() {
        # Set the step name
        [String] $Step = "LocalGroup"
        # Determine if joining the group is turned off
        If ($this.JoinLocalGroup -eq $false) {
            # Joining is turned off; record it as skipped and return
            $this.AddResult($Step,"Skipped",("Not adding " + $this.TargetName + " to the Hyper-V Administrators group."))
            return
        }
        # Set the group
        [String] $Group = $this.Settings.LocalGroup
        # Try to get the group by SID or by name
        Try {
            # Determine if the group is given as a SID
            If ($Group -match '^S-1-') {
                # Group is a SID
                $GroupObject = Get-LocalGroup -SID $Group -ErrorAction Stop
            } Else {
                # Group is a name
                $GroupObject = Get-LocalGroup -Name $Group -ErrorAction Stop
            }
            # Success
        } Catch {
            # Failure; record it and return
            $this.AddResult($Step,"Failed",("Unable to find the local group '" + $Group + "' (" + $_.Exception.Message + ")."))
            return
        }
        # Set the group's name and SID
        [String] $GroupName = $GroupObject.Name
        [String] $GroupSid = [String]$GroupObject.SID
        # Set up the member list
        [Boolean] $Listed = $false
        [String[]] $MemberSids = @()
        # Try to list the members; Get-LocalGroupMember fails on groups with orphaned SIDs, so fall back to adding and treating "already a member" as success
        Try {
            $MemberSids = @(Get-LocalGroupMember -Group $GroupObject -ErrorAction Stop | ForEach-Object { [String]$_.SID })
            $Listed = $true
            # Success
        } Catch {
            # Failure; log it and continue
            $this.ozoLogger.Write(("Unable to list the members of " + $GroupName + " (" + $_.Exception.Message + "); trying to add the account instead."),"Information")
        }
        # Determine if the desktop is signed in as another account than the one running the script, and no account was given
        If ([String]::IsNullOrEmpty($this.DesktopSid) -eq $false) {
            # Set the hint that names the -Member command
            [String] $Hint = "Your desktop is signed in as " + $this.DesktopName + "; to add that account instead, run again with -Member " + [OZOLabPrerequisites]::QuoteArgument($this.DesktopName) + "."
            # Determine if the desktop account is already a member; this is the rerun after a restart, so don't ask again
            If ($Listed -eq $true -And $MemberSids -contains $this.DesktopSid) {
                # Desktop account is a member; make it the target
                $this.SetTarget($this.DesktopSid,$this.DesktopName)
            # ElseIf determine if the running account is already a member
            } ElseIf ($Listed -eq $true -And $MemberSids -contains $this.CurrentUserSid) {
                # Running account is a member, as chosen on an earlier run; log the hint instead of asking
                $this.ozoLogger.Write($Hint,"Information")
            # ElseIf determine if -WhatIf is used
            } ElseIf ($this.WhatIfMode -eq $true) {
                # -WhatIf is used; never ask, record it as declined and return
                $this.AddResult($Step,"Declined",("Would add " + $this.CurrentUserName + " to " + $GroupName + ". " + $Hint))
                return
            } Else {
                # No account is a member yet; ask which account to add, unless the session can't prompt
                [String] $Answer = ""
                # Determine if the session can prompt
                If ($this.NonInteractive -eq $false) {
                    # Session can prompt; ask the question
                    $this.ozoLogger.Write(("This script is running as " + $this.CurrentUserName + ", but your desktop is signed in as " + $this.DesktopName + ". Add " + $this.DesktopName + " to " + $GroupName + "? Y adds " + $this.DesktopName + ", so it can use Hyper-V without elevating; N adds " + $this.CurrentUserName + " instead. This gives the account you choose near-administrator access to this computer. Answer N if you keep a separate administrator account on purpose."),"Information")
                    # Try to read the answer
                    Try {
                        $Answer = Get-OZOYesNo
                        # Success
                    } Catch {
                        # Failure; treat it as no answer
                        $Answer = ""
                    }
                }
                # Determine if the answer is yes
                If ($Answer -eq "y") {
                    # Answer is yes; make the desktop account the target
                    $this.SetTarget($this.DesktopSid,$this.DesktopName)
                # ElseIf determine if the answer is no
                } ElseIf ($Answer -eq "n") {
                    # Answer is no; keep the running account and say what that means
                    $this.ozoLogger.Write(($this.DesktopName + " will still need to elevate to use Hyper-V Manager and the lab scripts."),"Information")
                } Else {
                    # No answer; add the running account, as without a desktop account, and log the hint
                    $this.ozoLogger.Write(("Unable to ask which account to add, so adding " + $this.CurrentUserName + ". " + $Hint),"Information")
                }
            }
        }
        # Set the removal command for the target account
        [String] $Removal = [OZOLabPrerequisites]::GetRemovalCommand($GroupSid,$this.TargetName,$this.TargetSid)
        # Determine if the target account is a member
        If ($Listed -eq $true -And $MemberSids -contains $this.TargetSid) {
            # Target is a member; record it as satisfied and return
            $this.GroupRemovalCommand = $Removal
            $this.AddResult($Step,"Satisfied",($this.TargetName + " is a member of " + $GroupName + "."))
            return
        }
        # Determine if the target isn't the elevated account running the script, which is an administrator by definition
        If ($this.TargetIsCurrent -eq $false) {
            # Target is another account; warn about what the membership grants
            $this.WarnLocalGroupPrivilege($GroupName)
        }
        # Determine if ShouldProcess confirms adding the account
        If ($this.Cmdlet.ShouldProcess($GroupName,("Add " + $this.TargetName + " to the local group"))) {
            # Try to add the account by SID
            Try {
                Add-LocalGroupMember -Group $GroupObject -Member $this.TargetSid -Confirm:$false -ErrorAction Stop
                # Account added; set the removal command and record the change
                $this.GroupRemovalCommand = $Removal
                $this.AddResult($Step,"Changed",("Added " + $this.TargetName + " to " + $GroupName + ". " + $this.TargetName + " must sign out and back in for it to take effect."))
                # Success
            } Catch {
                # Failure; determine if the account was already a member
                If ($_.Exception.GetType().Name -eq "MemberExistsException" -Or [String]$_.FullyQualifiedErrorId -like "MemberExists*") {
                    # Account was already a member; record it as satisfied
                    $this.GroupRemovalCommand = $Removal
                    $this.AddResult($Step,"Satisfied",($this.TargetName + " is a member of " + $GroupName + "."))
                } Else {
                    # Account couldn't be added; record the failure
                    $this.AddResult($Step,"Failed",("Unable to add " + $this.TargetName + " to " + $GroupName + " (" + $_.Exception.Message + "). Add it manually; " + $this.TargetName + " must then sign out and back in."))
                }
            }
        } Else {
            # ShouldProcess does not confirm
            $this.AddResult($Step,"Declined",("Would add " + $this.TargetName + " to " + $GroupName + "."))
        }
    }
    # METHODS: SetTarget method
    Hidden [Void] SetTarget([String]$Sid,[String]$Name) {
        # Make another account the one to add
        $this.TargetSid = $Sid
        $this.TargetName = $Name
        $this.TargetIsCurrent = ($Sid -eq $this.CurrentUserSid)
    }
    # METHODS: WarnLocalGroupPrivilege method
    Hidden [Void] WarnLocalGroupPrivilege([String]$GroupName) {
        # Set the warning text
        [String] $Risk = $GroupName + " membership is close to full administrator access to this computer: anything running as " + $this.TargetName + " can use Hyper-V to take control of it. Remove it when you've finished with the lab (command in the summary)."
        # Get the account's Administrators membership
        [String] $Membership = $this.GetAdministratorMembership()
        # Determine if the account is not an administrator
        If ($Membership -eq "No") {
            # Account is not an administrator; warn
            $this.ozoLogger.Write(($this.TargetName + " isn't a local administrator. " + $Risk),"Warning")
        # ElseIf determine if the membership can't be determined
        } ElseIf ($Membership -ne "Yes") {
            # Membership can't be determined; say so rather than guess
            $this.ozoLogger.Write(("Unable to determine whether " + $this.TargetName + " is a local administrator (" + $Membership + "). " + $Risk),"Warning")
        }
    }
    # METHODS: GetAdministratorMembership method
    Hidden [String] GetAdministratorMembership() {
        # Try to list the members of Administrators
        Try {
            $Members = @(Get-LocalGroupMember -SID "S-1-5-32-544" -ErrorAction Stop)
            # Success
        } Catch {
            # Failure; return the reason
            return ("the Administrators group can't be listed: " + $_.Exception.Message)
        }
        # Determine if the account is a direct member
        If (@($Members | ForEach-Object { [String]$_.SID }) -contains $this.TargetSid) {
            # Account is a direct member; return Yes
            return "Yes"
        }
        # Set the groups in Administrators; the account may belong to one, which can't be resolved reliably for domain groups
        [String[]] $Groups = @($Members | Where-Object { [String]$_.ObjectClass -eq "Group" } | ForEach-Object { [String]$_.Name })
        # Determine if any group is a member
        If ($Groups.Count -gt 0) {
            # Group is a member; return the reason membership can't be determined
            return ("it may be a member through " + ($Groups -join ", "))
        }
        # No group is a member; return No
        return "No"
    }
    # METHODS: StepAdk method
    Hidden [Void] StepAdk() {
        # Set the step name and paths
        [String] $Step = "ADK"
        [String] $Oscdimg = $this.Settings.OscdimgExePath
        [String] $Sim = $this.Settings.SimExePath
        # Determine if both tools are present
        If ((Test-Path -LiteralPath $Oscdimg -PathType Leaf) -eq $true -And (Test-Path -LiteralPath $Sim -PathType Leaf) -eq $true) {
            # Tools are present; record it as satisfied and return
            $this.AddResult($Step,"Satisfied","The Windows ADK Deployment Tools are installed.")
            return
        }
        # Determine if ShouldProcess confirms the installation
        If ($this.Cmdlet.ShouldProcess("Windows ADK Deployment Tools","Download and install")) {
            # Try to download, verify and install
            Try {
                # Set the installer path in the temporary folder that only administrators can change; a -WinAdkPath the operator gives only receives a copy, because another account may be able to change a file there between its check and its run
                [String] $Installer = Join-Path -Path $this.GetTempDirectory() -ChildPath "adksetup.exe"
                # Log and download the installer
                $this.ozoLogger.Write("Downloading the Windows ADK installer.","Information")
                $this.InvokeDownload($this.Settings.WinAdkFileUri,$Installer,"")
                # Determine if the installer is not the Windows ADK signed by Microsoft; never run it if not
                [String] $Refusal = $this.TestAdkInstaller($Installer)
                If ([String]::IsNullOrEmpty($Refusal) -eq $false) {
                    # Installer refused; record the failure and return
                    $this.AddResult($Step,"Failed",("Refused to run the downloaded installer: " + $Refusal + " Download the Windows ADK from " + $this.AdkLearnURL + ", install its Deployment Tools, and run this script again."))
                    return
                }
                # Save a copy of the checked installer where the operator asked, if they did; the script never reads it back
                $this.SaveOperatorCopy($Installer,[String]$this.Settings.WinAdkPath,"Windows ADK installer")
                # Log and start the installer
                $this.ozoLogger.Write(("Installing the Windows ADK Deployment Tools; this can take up to " + $this.AdkTimeoutMinutes + " minutes."),"Information")
                $Process = Start-Process -FilePath $Installer -ArgumentList @("/quiet","/norestart","/features","OptionId.DeploymentTools") -PassThru -ErrorAction Stop
                # Read the handle, so the exit code is kept after the process ends
                $null = $Process.Handle
                # Determine if the installer did not finish in time
                If ($Process.WaitForExit($this.AdkTimeoutMinutes * 60000) -eq $false) {
                    # Installer did not finish; try to stop it
                    Try { $Process.Kill() } Catch { $this.ozoLogger.Write(("Unable to stop the ADK installer (" + $_.Exception.Message + ")."),"Warning") }
                    # Record the failure and return
                    $this.AddResult($Step,"Failed",("The ADK installer did not finish within " + $this.AdkTimeoutMinutes + " minutes. Install the Deployment Tools from " + $this.AdkLearnURL + ", and run this script again."))
                    return
                }
                # Get the installer's exit code
                [Int32] $Code = $Process.ExitCode
                # Determine if the exit code is a failure; 0 is success and 3010 is success with a restart needed
                If ($Code -ne 0 -And $Code -ne 3010) {
                    # Exit code is a failure; record it and return
                    $this.AddResult($Step,"Failed",("The ADK installer failed with exit code " + $Code + ". Install the Deployment Tools from " + $this.AdkLearnURL + ", and run this script again."))
                    return
                }
                # Determine if the tools are still missing
                If ((Test-Path -LiteralPath $Oscdimg -PathType Leaf) -eq $false -Or (Test-Path -LiteralPath $Sim -PathType Leaf) -eq $false) {
                    # Tools are missing; record the failure and return
                    $this.AddResult($Step,"Failed",("The ADK installer finished, but '" + $Oscdimg + "' or '" + $Sim + "' is missing."))
                    return
                }
                # Determine if the installer asked for a restart
                If ($Code -eq 3010) {
                    # Restart needed; record it
                    $this.RestartPending = $true
                    $this.AddResult($Step,"RestartRequired","Installed the Windows ADK Deployment Tools; the installer asks for a restart.")
                } Else {
                    # No restart needed; record the change
                    $this.AddResult($Step,"Changed","Installed the Windows ADK Deployment Tools.")
                }
                # Success
            } Catch {
                # Failure; record it
                $this.AddResult($Step,"Failed",("Unable to download or install the Windows ADK (" + $_.Exception.Message + "). Install its Deployment Tools from " + $this.AdkLearnURL + ", and run this script again."))
            }
        } Else {
            # ShouldProcess does not confirm
            $this.AddResult($Step,"Declined","Would download and install the Windows ADK Deployment Tools.")
        }
    }
    # METHODS: TestAdkInstaller method
    Hidden [String] TestAdkInstaller([String]$Path) {
        # Get the signature; Status is Valid only when the signature and its chain are trusted
        $Signature = Get-AuthenticodeSignature -LiteralPath $Path -ErrorAction Stop
        # Determine if the signature is not valid
        If ([String]$Signature.Status -ne "Valid") {
            # Signature is not valid; return the reason
            return ("its Authenticode signature is " + [String]$Signature.Status + ".")
        }
        # Get the signer and issuer
        [String] $Subject = $Signature.SignerCertificate.Subject
        [String] $Issuer = $Signature.SignerCertificate.Issuer
        # Determine if the signer or issuer is not Microsoft Corporation
        If ($Subject -notmatch '(^|, )CN=Microsoft Corporation(,|$)' -Or $Subject -notmatch '(^|, )O=Microsoft Corporation(,|$)' -Or $Issuer -notmatch '(^|, )O=Microsoft Corporation(,|$)') {
            # Signer is not Microsoft Corporation; return the reason
            return ("it is signed by '" + $Subject + "', not Microsoft Corporation.")
        }
        # Get the product name; the old link now serves the Windows Driver Kit, which is also signed by Microsoft
        [String] $Product = (Get-Item -LiteralPath $Path -ErrorAction Stop).VersionInfo.ProductName
        # Determine if the product is not the Windows ADK
        If ($Product -notmatch '^Windows Assessment and Deployment Kit') {
            # Product is not the Windows ADK; return the reason
            return ("its product name is '" + $Product + "', not 'Windows Assessment and Deployment Kit'.")
        }
        # Installer is acceptable; return an empty string
        return ""
    }
    # METHODS: StepLabResources method
    Hidden [Void] StepLabResources() {
        # Set the step name and path
        [String] $Step = "LabResources"
        [String] $LabPath = $this.Settings.LabPath
        # Set the legacy folder path
        [String] $LegacyPath = Join-Path -Path $Env:SystemDrive -ChildPath "ozo-ad-lab"
        # Determine if the default path is used and the legacy folder exists
        If ($this.LabPathBound -eq $false -And (Test-Path -LiteralPath $LegacyPath -PathType Container) -eq $true) {
            # Legacy folder exists; warn only, because it may hold ISOs the operator wants to keep
            $this.ozoLogger.Write(("Found the older folder '" + $LegacyPath + "'. This version uses '" + $LabPath + "' and doesn't change or use the older folder; remove it when you no longer need it."),"Warning")
        }
        # Determine if the path is a file
        If ((Test-Path -LiteralPath $LabPath -PathType Leaf) -eq $true) {
            # Path is a file; record the failure and return
            $this.AddResult($Step,"Failed",("'" + $LabPath + "' is a file. Remove it, or choose another -LabPath."))
            return
        }
        # Determine if the folder exists
        If ((Test-Path -LiteralPath $LabPath -PathType Container) -eq $true) {
            # Folder exists; get its missing items, and set aside Mount, which this script creates because Git doesn't keep the empty folder in a release or a hand-filled copy (D19)
            [String[]] $Missing = $this.GetMissingLabItems($LabPath)
            [Boolean] $MountMissing = ($Missing -contains "Mount")
            [String[]] $Fatal = @($Missing | Where-Object { $_ -ne "Mount" })
            # Determine if anything other than Mount is missing
            If ($Fatal.Count -gt 0) {
                # Folder is incomplete; record the failure and return
                $this.AddResult($Step,"Failed",("'" + $LabPath + "' is incomplete (missing " + ($Fatal -join ", ") + "). Remove or rename it, and run this script again."))
                return
            }
            # Folder is complete apart from Mount; make sure it was created by an administrator, that only administrators (and the operator, in Builds) can change it, that it has no other operator and that it holds no junctions or symbolic links
            [String] $Refusal = $this.TestLabAcl($LabPath)
            # Determine if the folder was refused
            If ([String]::IsNullOrEmpty($Refusal) -eq $false) {
                # Folder was refused; record the failure and return
                $this.AddResult($Step,"Failed",$Refusal)
                return
            }
            # Folder passed; set the full paths and the operator's name; .NET resolves a relative path against the process's folder, not PowerShell's
            [String] $LabFullPath = $this.Cmdlet.GetUnresolvedProviderPathFromPSPath($LabPath)
            [String] $MountPath = Join-Path -Path $LabFullPath -ChildPath "Mount"
            [String] $Access = $this.GetAccessText($LabFullPath)
            # Find the Builds folders it lacks; this script doesn't add them to an existing folder
            [String[]] $MissingBuilds = [OZOLabPrerequisites]::GetBuildFolders($LabFullPath,$false)
            # Determine if any are missing
            If ($MissingBuilds.Count -gt 0) {
                # Folders are missing; warn and say how to get them
                $this.ozoLogger.Write(("'" + $LabPath + "' doesn't have " + [OZOLabPrerequisites]::JoinNames($MissingBuilds) + ", because it is from an earlier version of the lab, so ozo-lab-customize-isos can't build every custom ISO. To get what's missing, move '" + $LabPath + "' aside, run this script again, which creates a new one, and copy any changes you made in Builds into it."),"Warning")
            }
            # Try to find, and then make, the changes the operator layout still needs (D20); a folder from an earlier version is strictly admin-only and is migrated here
            Try {
                # Find the changes without making them
                [System.Collections.Generic.List[String]] $Needed = @()
                # Determine if Mount is missing; this script creates it because Git doesn't keep the empty folder in a release or a hand-filled copy (D19)
                If ($MountMissing -eq $true) {
                    # Mount is missing; it needs creating
                    $Needed.Add("create Mount")
                }
                # Iterate over the layout changes still needed; keep each
                ForEach ($Change in $this.SetLabLayout($LabFullPath,$this.TargetSid,$false)) { $Needed.Add($Change) }
                # Determine if nothing is needed
                If ($Needed.Count -eq 0) {
                    # Nothing is needed; record it as satisfied and return
                    $this.AddResult($Step,"Satisfied",("'" + $LabPath + "' is complete. " + $Access))
                    return
                }
                # Determine if ShouldProcess confirms the changes
                If ($this.Cmdlet.ShouldProcess($LabPath,("Update the lab folder: " + ($Needed -join "; ")))) {
                    # Determine if Mount is missing
                    If ($MountMissing -eq $true) {
                        # Mount is missing; create it admin-only, owned by Administrators, before the operator's read access is added to the folder
                        $this.NewLabMount($MountPath)
                    }
                    # Make the remaining changes
                    $null = $this.SetLabLayout($LabFullPath,$this.TargetSid,$true)
                    # Record the change
                    $this.AddResult($Step,"Changed",("'" + $LabPath + "' is complete; updated it (" + ($Needed -join "; ") + "). " + $Access))
                } Else {
                    # ShouldProcess does not confirm
                    $this.AddResult($Step,"Declined",("'" + $LabPath + "' is complete; would update it (" + ($Needed -join "; ") + ")."))
                }
                # Success
            } Catch {
                # Failure; record it
                $this.AddResult($Step,"Failed",("Unable to update '" + $LabPath + "' (" + $_.Exception.Message + "). Run this script again; if the error repeats, remove '" + $LabPath + "' after saving any files you changed in Builds."))
            }
            return
        }
        # Determine if ShouldProcess confirms downloading the release
        If ($this.Cmdlet.ShouldProcess($LabPath,"Download and extract the OZO Lab release")) {
            # Set the full paths of the lab folder and of the staging folder beside it, so the final move is a rename on the same volume; .NET resolves a relative path against the process's folder, not PowerShell's
            [String] $LabFullPath = $this.Cmdlet.GetUnresolvedProviderPathFromPSPath($LabPath)
            [String] $Staging = Join-Path -Path (Split-Path -Path $LabFullPath -Parent) -ChildPath ((Split-Path -Path $LabFullPath -Leaf) + "." + [Guid]::NewGuid().Guid.Substring(0,8) + ".partial")
            [Boolean] $StagingCreated = $false
            # Try to download, extract and move the release into place
            Try {
                # Get the release and its zipball URL
                $Release = Invoke-RestMethod -Uri $this.Settings.LabReleaseUri -ErrorAction Stop
                $ZipProperty = $Release.PSObject.Properties["zipball_url"]
                # Determine if the release has no zipball URL
                If ($null -eq $ZipProperty -Or [String]::IsNullOrEmpty([String]$ZipProperty.Value)) {
                    # Release has no zipball URL; throw
                    throw ("the release at '" + $this.Settings.LabReleaseUri + "' has no zipball_url")
                }
                # Set the archive path in the temporary folder that only administrators can change; a -LabZipPath the operator gives only receives a copy, because another account may be able to change a file there before it is expanded
                [String] $ZipPath = Join-Path -Path $this.GetTempDirectory() -ChildPath "ozo-lab.zip"
                # Log and download the archive
                $this.ozoLogger.Write("Downloading the OZO Lab release.","Information")
                $this.InvokeDownload([String]$ZipProperty.Value,$ZipPath,"")
                # Expand the archive into a new folder inside the temporary folder
                [String] $Extract = Join-Path -Path $this.GetTempDirectory() -ChildPath "extract"
                $null = New-Item -ItemType Directory -Path $Extract -Confirm:$false -ErrorAction Stop
                Expand-Archive -LiteralPath $ZipPath -DestinationPath $Extract -Confirm:$false -ErrorAction Stop
                # Get the archive's top-level items
                $Top = @(Get-ChildItem -LiteralPath $Extract -Force -ErrorAction Stop)
                # Determine if the archive does not hold exactly one top-level folder
                If ($Top.Count -ne 1 -Or $Top[0].PSIsContainer -eq $false) {
                    # Archive doesn't hold one folder; throw
                    throw "the release archive doesn't hold exactly one top-level folder"
                }
                # Determine if the archive is from the expected commit; GitHub names the folder <owner>-<repository>-<short commit>
                [String] $Refusal = [OZOLabPrerequisites]::TestReleaseCommit($Top[0].Name,[String]$this.Settings.LabReleaseCommit)
                If ([String]::IsNullOrEmpty($Refusal) -eq $false) {
                    # Archive is from another commit; throw
                    throw $Refusal
                }
                # Create the staging folder for administrators only, and copy the release into it
                $this.NewSecureDirectory($Staging)
                $StagingCreated = $true
                # Iterate over the release's top-level items; copy each into the staging folder
                ForEach ($Item in @(Get-ChildItem -LiteralPath $Top[0].FullName -Force -ErrorAction Stop)) {
                    Copy-Item -LiteralPath $Item.FullName -Destination $Staging -Recurse -Force -Confirm:$false -ErrorAction Stop
                }
                # Determine if ISO is missing; the ISO customization needs it
                [String] $FolderPath = Join-Path -Path $Staging -ChildPath "ISO"
                If ((Test-Path -LiteralPath $FolderPath -PathType Container) -eq $false) {
                    # ISO is missing; create it, inheriting the staging folder's ACL
                    $null = New-Item -ItemType Directory -Path $FolderPath -Confirm:$false -ErrorAction Stop
                }
                # Determine if Mount is missing; it stays admin-only, so it gets its own protected ACL (D20)
                $FolderPath = Join-Path -Path $Staging -ChildPath "Mount"
                If ((Test-Path -LiteralPath $FolderPath -PathType Container) -eq $false) {
                    # Mount is missing; create it admin-only
                    $this.NewSecureDirectory($FolderPath)
                }
                # Determine if the release is incomplete
                [String[]] $Missing = $this.GetMissingLabItems($Staging)
                If ($Missing.Count -gt 0) {
                    # Release is incomplete; throw
                    throw ("the release is missing " + ($Missing -join ", "))
                }
                # Make Administrators the owner of everything copied, so a later run can tell this folder from one another account created
                $this.SetAdministratorsOwner($Staging)
                # Give the operator read access to the folder and Modify in the Builds folders, while the staging folder is still out of reach (D20)
                $null = $this.SetLabLayout($Staging,$this.TargetSid,$true)
                # Move the staging folder into place with .NET, which fails if the lab folder appeared during the download; Move-Item would move the staging folder inside it instead
                [System.IO.Directory]::Move($Staging,$LabFullPath)
                # Staging folder is now the lab folder; record the change
                $StagingCreated = $false
                $this.AddResult($Step,"Changed",("Extracted the OZO Lab release to '" + $LabPath + "'. " + $this.GetAccessText($LabFullPath)))
                # Find the Builds folders the release lacks
                [String[]] $MissingBuilds = [OZOLabPrerequisites]::GetBuildFolders($LabFullPath,$false)
                # Determine if any are missing
                If ($MissingBuilds.Count -gt 0) {
                    # Folders are missing; warn, without suggesting a new download, which would be the same release
                    $this.ozoLogger.Write(("The OZO Lab release doesn't have " + [OZOLabPrerequisites]::JoinNames($MissingBuilds) + ", so ozo-lab-customize-isos can't build every custom ISO."),"Warning")
                }
                # Save a copy of the checked archive where the operator asked, if they did; the script never reads it back
                $this.SaveOperatorCopy($ZipPath,[String]$this.Settings.LabZipPath,"OZO Lab release archive")
                # Success
            } Catch {
                # Failure; record it
                $this.AddResult($Step,"Failed",("Unable to download or extract the OZO Lab release (" + $_.Exception.Message + "). Check your internet connection and run this script again."))
            } Finally {
                # Determine if the staging folder is left over; it is this run's, so it is safe to remove
                If ($StagingCreated -eq $true -And (Test-Path -LiteralPath $Staging) -eq $true) {
                    # Staging folder is left over; remove it
                    Remove-Item -LiteralPath $Staging -Recurse -Force -Confirm:$false -ErrorAction SilentlyContinue
                }
            }
        } Else {
            # ShouldProcess does not confirm
            $this.AddResult($Step,"Declined",("Would download and extract the OZO Lab release to '" + $LabPath + "'."))
        }
    }
    # METHODS: TestReleaseCommit static method
    static [String] TestReleaseCommit([String]$FolderName,[String]$Expected) {
        # Determine if no commit is pinned; the placeholder SET-AT-RELEASE isn't a commit
        If ($Expected -notmatch '^[0-9a-fA-F]{7,40}$') {
            # No commit is pinned; return the reason
            return ("this copy of the script has no pinned OZO Lab release commit (-LabReleaseCommit is '" + $Expected + "'), so it can't check the release; use a released version of the script, or pass -LabReleaseCommit")
        }
        # Determine if the folder name carries a commit
        If ($FolderName -notmatch '^onezeroone-dev-OZO-(AD-)?Lab-([0-9a-f]{7,40})$') {
            # Folder name carries no commit; return the reason
            return ("the release archive's folder is named '" + $FolderName + "', not onezeroone-dev-OZO-Lab-<commit>")
        }
        # Set the commit from the folder name
        [String] $Actual = $Matches[2]
        # Determine if one commit is a prefix of the other; GitHub uses a short commit, and the pin may be the full one
        If ($Expected.ToLowerInvariant().StartsWith($Actual.ToLowerInvariant()) -eq $false -And $Actual.ToLowerInvariant().StartsWith($Expected.ToLowerInvariant()) -eq $false) {
            # Commits differ; return the reason
            return ("the release archive is from commit " + $Actual + ", not the pinned commit " + $Expected)
        }
        # Commits match; return an empty string
        return ""
    }
    # METHODS: GetMissingLabItems method
    Hidden [String[]] GetMissingLabItems([String]$Path) {
        # Set up the list of missing folders
        [System.Collections.Generic.List[String]] $Missing = @()
        # Iterate over the folders that the ISO customization needs
        ForEach ($Item in @("Builds\Windows Client","Builds\Windows Server","WIM\Windows Client","WIM\Windows Server","ISO","Mount")) {
            # Determine if the folder is missing
            If ((Test-Path -LiteralPath (Join-Path -Path $Path -ChildPath $Item) -PathType Container) -eq $false) {
                # Folder is missing; add it
                $Missing.Add($Item)
            }
        }
        # Return the missing folders
        return $Missing.ToArray()
    }
    # METHODS: NewLabMount method
    Hidden [Void] NewLabMount([String]$MountPath) {
        # Create Mount with the admin-only ACL in one step, and make Administrators its owner, because an elevated account's new folder may be owned by that account
        $this.NewSecureDirectory($MountPath)
        $this.SetAdministratorsOwner($MountPath)
    }
    # METHODS: TestLabAcl method
    Hidden [String] TestLabAcl([String]$LabPath) {
        # Set the start and end of the refusal messages
        [String] $Refusing = "Refusing to use '" + $LabPath + "': "
        [String] $Remove = " Remove '" + $LabPath + "' and run this script again."
        # Try to check the folder
        Try {
            # Set the full path; the walk below compares full paths
            [String] $FullPath = (Resolve-Path -LiteralPath $LabPath -ErrorAction Stop).ProviderPath
            # Determine if the folder itself is a junction or symbolic link; it could lead anywhere, and the OZO Lab release never contains one
            If (([System.IO.File]::GetAttributes($FullPath) -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                # Folder is a reparse point; return the refusal
                return ($Refusing + "it is a junction or symbolic link (a reparse point), which this script never creates." + $Remove)
            }
            # Read the folder's owner and access control list
            $Acl = Get-Acl -LiteralPath $LabPath -ErrorAction Stop
            # Determine if the folder isn't owned by Administrators or SYSTEM; this script sets that owner when it creates the folder, and a standard user can't
            If ([OZOLabPrerequisites]::TestTrustedOwner($Acl) -eq $false) {
                # Owner isn't trusted; return the refusal
                return ($Refusing + "it isn't owned by Administrators or SYSTEM, so another account may have created or changed it." + $Remove)
            }
            # Determine if the folder inherits permissions from its parent; this script blocks inheritance when it creates the folder
            If ([Boolean]$Acl.AreAccessRulesProtected -eq $false) {
                # Folder inherits; return the refusal
                return ($Refusing + "it inherits permissions from the folder above it, so accounts other than Administrators and SYSTEM may be able to change it." + $Remove)
            }
            # Load-bearing (D22): the operator can turn any of the Builds folders, or anything in them, into a junction, and this walk is what refuses it before any elevated write; keep it before every change to the folder
            # Find the first junction or symbolic link in the folder from the listing's attributes, and keep every other item to check its permissions; PowerShell 7 doesn't follow reparse points when listing, but Windows PowerShell 5.1 follows junctions with -Recurse, so stopping at the first match keeps it from walking through one; Mount is checked but not searched, because a Windows image left mounted there holds junctions of its own
            [System.Collections.Generic.List[String]] $Items = @()
            $Link = Get-ChildItem -LiteralPath $LabPath -Force -ErrorAction Stop | ForEach-Object {
                # Return the top-level item
                $_
                # Determine if the item is a folder to search: not Mount, and not itself a reparse point
                If ($_.PSIsContainer -eq $true -And $_.Name -ne "Mount" -And ($_.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) {
                    # Item is a folder to search; return everything in it
                    Get-ChildItem -LiteralPath $_.FullName -Recurse -Force -ErrorAction Stop
                }
            } | ForEach-Object {
                # Determine if the item is a reparse point
                If (($_.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                    # Item is a reparse point; return it, which stops the walk
                    $_
                } Else {
                    # Item is ordinary; keep its path
                    $Items.Add($_.FullName)
                }
            } | Select-Object -First 1
            # Determine if the folder holds a junction or symbolic link
            If ($null -ne $Link) {
                # Folder holds a reparse point; return the refusal
                return ($Refusing + "'" + $Link.FullName + "' is a junction or symbolic link (a reparse point), which the OZO Lab release never contains." + $Remove)
            }
            # Set the folders where the operator may have Modify
            [String[]] $Builds = @([OZOLabPrerequisites]::BuildFolders | ForEach-Object { Join-Path -Path $FullPath -ChildPath $_ })
            # Set up the operators found and the other accounts with permissions, by SID, with the first item each was found on
            [System.Collections.Generic.List[String]] $Operators = @()
            $Extra = [Ordered]@{}
            # Iterate over the folder and everything in it; only explicit Allow entries matter, because the folder blocks inheritance and a Deny entry only takes access away
            ForEach ($ItemPath in @(@($FullPath) + $Items.ToArray())) {
                # Set the item's kind: the lab folder, one of the Builds folders, or anything else
                [Boolean] $IsRoot = ($ItemPath -eq $FullPath)
                [Boolean] $IsBuild = ($Builds -contains $ItemPath)
                # Start from the lab folder's access list, read above
                $ItemAcl = $Acl
                # Determine if the item isn't the lab folder; read its own access list
                If ($IsRoot -eq $false) { $ItemAcl = Get-Acl -LiteralPath $ItemPath -ErrorAction Stop }
                # Iterate over the item's explicit Allow entries
                ForEach ($Rule in [OZOLabPrerequisites]::GetExplicitAllowRules($ItemAcl)) {
                    [String] $Sid = $Rule.IdentityReference.Value
                    [Int64] $Mask = [OZOLabPrerequisites]::GetRightsMask($Rule)
                    # Determine if the entry is for Administrators or SYSTEM
                    If (@("S-1-5-32-544","S-1-5-18") -contains $Sid) {
                        # Administrators or SYSTEM; go to the next entry
                        continue
                    }
                    # Determine if the entry is the OWNER RIGHTS limit in a Builds folder, checked like the operator's: on the folder itself and inside it
                    If ($IsBuild -eq $true -And $Sid -eq "S-1-3-4" -And [OZOLabPrerequisites]::TestBuildRuleWithin($Rule,$Mask) -eq $true) {
                        # OWNER RIGHTS limit; go to the next entry
                        continue
                    }
                    # Determine if the entry is an operator's: a single user account, as -Member accepts, with read and list on the lab folder, or, in a Builds folder, at most read, list and CreateRights on the folder itself and Modify inside it (D22); a group such as Authenticated Users is never an operator
                    If ([String]::IsNullOrEmpty([OZOLabPrerequisites]::TestAllowedSid($Sid,$Sid)) -eq $true -And (($IsRoot -eq $true -And [OZOLabPrerequisites]::TestRightsWithin($Mask,[OZOLabPrerequisites]::ReadRights) -eq $true) -Or ($IsBuild -eq $true -And [OZOLabPrerequisites]::TestBuildRuleWithin($Rule,$Mask) -eq $true))) {
                        # Operator's entry; determine if its SID is new, and keep it once
                        If ($Operators -notcontains $Sid) { $Operators.Add($Sid) }
                        continue
                    }
                    # Entry this script never gives; determine if its SID is new, and keep it once with the item
                    If ($Extra.Contains($Sid) -eq $false) { $Extra[$Sid] = $ItemPath }
                }
            }
            # Iterate over the operators found; the lab folder has one operator, so refuse another account's
            ForEach ($Sid in $Operators) {
                # Determine if this operator isn't this run's
                If ($Sid -ne $this.TargetSid) {
                    # Another operator; return the refusal naming both accounts
                    [String] $Name = [OZOLabPrerequisites]::GetAccountName($Sid)
                    return ($Refusing + "it is set up for " + $Name + " (" + $Sid + "), but this run's account is " + $this.TargetName + " (" + $this.TargetSid + "); the lab folder has one operator. Run this script again with -Member " + [OZOLabPrerequisites]::QuoteArgument($Name) + ", or remove " + $Name + "'s permissions with: " + [OZOLabPrerequisites]::GetIcaclsRemoval($LabPath,$Sid) + " and run it again.")
                }
            }
            # Iterate over the other accounts with permissions
            ForEach ($Sid in @($Extra.Keys)) {
                # Set the account's name and the command that removes its permissions
                [String] $Name = [OZOLabPrerequisites]::GetAccountName($Sid)
                [String] $Removal = [OZOLabPrerequisites]::GetIcaclsRemoval($LabPath,$Sid)
                # Set what follows the removal command: icacls removes all of the account's permissions, and when it is this run's operator, the next run gives back the ones the layout needs
                [String] $AfterRemoval = ""
                # Determine if the account is this run's operator; add the rerun
                If ($Sid -eq $this.TargetSid) { $AfterRemoval = " Then run this script again, which gives " + $Name + " the access it needs." }
                # Determine if the account is a local administrator, who could change the folder anyway
                If ($this.TestLocalAdministrator($Sid) -eq $true) {
                    # Local administrator; warn and keep the folder
                    $this.ozoLogger.Write(($Name + " (" + $Sid + ") has permissions on '" + $Extra[$Sid] + "' that this script doesn't give. " + $Name + " is a local administrator, so the folder is still used; to remove them, run: " + $Removal + $AfterRemoval),"Warning")
                # ElseIf determine if the account is this run's operator, whose own permissions are too broad
                } ElseIf ($Sid -eq $this.TargetSid) {
                    # Account is this run's operator; return the refusal with the command that removes its permissions and the rerun that restores them
                    return ($Refusing + $Name + " (" + $Sid + ") has permissions on '" + $Extra[$Sid] + "' that this script doesn't give. Remove them with: " + $Removal + $AfterRemoval)
                } Else {
                    # Another account; return the refusal with the command that removes its permissions
                    return ($Refusing + $Name + " (" + $Sid + ") has permissions on '" + $Extra[$Sid] + "' that this script doesn't give, so another account may have changed what's in it. Remove them with: " + $Removal + " Then check the files in Builds, and run this script again.")
                }
            }
            # Folder is owned by Administrators or SYSTEM, only administrators and this run's operator have access, and it holds no reparse points; return an empty string
            return ""
        } Catch {
            # Failure; return the reason
            return ("Unable to check '" + $LabPath + "' (" + $_.Exception.Message + ")." + $Remove)
        }
    }
    # METHODS: TestLocalAdministrator method
    Hidden [Boolean] TestLocalAdministrator([String]$Sid) {
        # Try to list the direct members of Administrators; an account that can't be confirmed isn't treated as an administrator
        Try {
            return (@(Get-LocalGroupMember -SID "S-1-5-32-544" -ErrorAction Stop | ForEach-Object { [String]$_.SID }) -contains $Sid)
        } Catch {
            # Failure; return false
            return $false
        }
    }
    # METHODS: GetIcaclsRemoval static method
    static [String] GetIcaclsRemoval([String]$LabPath,[String]$Sid) {
        # Return the icacls command that removes the account's grants from the folder and everything in it; icacls needs a * before a SID
        return ("icacls " + [Char]34 + $LabPath + [Char]34 + " /remove:g *" + $Sid + " /T /C")
    }
    # PROPERTIES and METHODS for the operator layout (D20)
    # Read and list, as ReadAndExecute plus Synchronize; Modify plus Synchronize; and, on each Builds folder itself, create files and folders plus write its attributes and extended attributes (WriteData, AppendData, WriteExtendedAttributes, WriteAttributes: 0x116). With read and list, that adds up to FILE_GENERIC_WRITE, which File Explorer's New menu needs to offer file types (found on the real host, 2026-12-07); never DELETE, DeleteSubdirectoriesAndFiles, WRITE_DAC or WRITE_OWNER, so the operator can't delete or replace those folders or open up their permissions. The operator can still empty a Builds folder and turn it into a junction in place (WriteData or WriteAttributes is enough); the reparse-point walk in TestLabAcl, and Customize-ISOs' own checks, refuse that before any elevated write (D22)
    static [Int64] $ReadRights = 1179817
    static [Int64] $ModifyRights = 1245631
    static [Int64] $CreateRights = 278
    # The folders where the operator gets Modify: the only list, used both to give it and to check it, because if the two differed, TestLabAcl would refuse the permissions SetLabLayout gave. GetMissingLabItems doesn't use it, because a lab folder from before the Linux folders is still complete
    static [String[]] $BuildFolders = @("Builds\Windows Client","Builds\Windows Server","Builds\AlmaLinux","Builds\Debian")
    # METHODS: GetBuildFolders static method
    static [String[]] GetBuildFolders([String]$Path,[Boolean]$Present) {
        # Return the Builds folders that the lab folder has, or, if Present is false, the ones it lacks
        return @([OZOLabPrerequisites]::BuildFolders | Where-Object { (Test-Path -LiteralPath (Join-Path -Path $Path -ChildPath $_) -PathType Container) -eq $Present })
    }
    # METHODS: JoinNames static method
    static [String] JoinNames([String[]]$Names) {
        # Determine if there are fewer than two names
        If ($Names.Count -lt 2) {
            # There is nothing to join with "and"; return the name, or an empty string
            return ($Names -join "")
        }
        # Return the names with commas, and "and" before the last
        return (($Names[0..($Names.Count - 2)] -join ", ") + " and " + $Names[-1])
    }
    # METHODS: GetAccessText method
    Hidden [String] GetAccessText([String]$Path) {
        # Return who can use the lab folder, for the result messages
        return ("Only administrators can change it; " + $this.TargetName + " can read it and edit " + [OZOLabPrerequisites]::JoinNames([OZOLabPrerequisites]::GetBuildFolders($Path,$true)) + ".")
    }
    # METHODS: GetRightsMask static method
    static [Int64] GetRightsMask([Object]$Rule) {
        # Read the access mask as an unsigned number; generic rights, which icacls writes on inherit-only entries, read as negative numbers
        [Int64] $Mask = [Int64][BitConverter]::ToUInt32([BitConverter]::GetBytes([Int32]$Rule.FileSystemRights),0)
        # Determine if each generic right is set; map GENERIC_ALL, GENERIC_EXECUTE, GENERIC_WRITE and GENERIC_READ, in that order, to the file rights it stands for
        If (($Mask -band [Int64]268435456) -ne 0) { $Mask = $Mask -bor [Int64]2032127 }
        If (($Mask -band [Int64]536870912) -ne 0) { $Mask = $Mask -bor [Int64]1179808 }
        If (($Mask -band [Int64]1073741824) -ne 0) { $Mask = $Mask -bor [Int64]1179926 }
        If (($Mask -band [Int64]2147483648) -ne 0) { $Mask = $Mask -bor [Int64]1179785 }
        # Return the mask without the generic bits
        return ($Mask -band [Int64]268435455)
    }
    # METHODS: TestRightsWithin static method
    static [Boolean] TestRightsWithin([Int64]$Mask,[Int64]$Allowed) {
        # Return true when the mask grants nothing beyond the allowed rights
        return (($Mask -band (-bnot $Allowed)) -eq 0)
    }
    # METHODS: TestBuildRuleWithin static method
    static [Boolean] TestBuildRuleWithin([Object]$Rule,[Int64]$Mask) {
        # Determine if the entry applies to the Builds folder itself (not InheritOnly) and grants more there than read, list and CreateRights
        If (([Int32]$Rule.PropagationFlags -band 2) -eq 0 -And [OZOLabPrerequisites]::TestRightsWithin($Mask,([OZOLabPrerequisites]::CreateRights -bor [OZOLabPrerequisites]::ReadRights)) -eq $false) {
            # Entry grants too much on the folder itself; return false
            return $false
        }
        # Determine if the entry is inherited by files or folders inside (ObjectInherit or ContainerInherit) and grants more there than Modify
        If (([Int32]$Rule.InheritanceFlags -band 3) -ne 0 -And [OZOLabPrerequisites]::TestRightsWithin($Mask,[OZOLabPrerequisites]::ModifyRights) -eq $false) {
            # Entry grants too much inside; return false
            return $false
        }
        # Entry is within the layout on the folder and inside it; return true
        return $true
    }
    # METHODS: GetExplicitAllowRules static method
    static [Object[]] GetExplicitAllowRules([Object]$Acl) {
        # Return the explicit (not inherited) Allow entries
        return @($Acl.GetAccessRules($true,$false,[System.Security.Principal.SecurityIdentifier]) | Where-Object { [String]$_.AccessControlType -eq "Allow" })
    }
    # METHODS: TestGrant static method
    static [Boolean] TestGrant([Object]$Acl,[String]$Sid,[Int64]$Rights,[Boolean]$Self,[Boolean]$Children) {
        # Add up the account's explicit Allow entries by where they apply: the item itself, files inside and folders inside; .NET may merge or split entries, so compare what they grant, not their form
        [Int64] $SelfMask = 0
        [Int64] $FileMask = 0
        [Int64] $FolderMask = 0
        # Iterate over the item's explicit Allow entries
        ForEach ($Rule in [OZOLabPrerequisites]::GetExplicitAllowRules($Acl)) {
            # Determine if the entry is for another account
            If ($Rule.IdentityReference.Value -ne $Sid) { continue }
            [Int64] $Mask = [OZOLabPrerequisites]::GetRightsMask($Rule)
            # Determine if the entry applies to the item itself (not InheritOnly)
            If (([Int32]$Rule.PropagationFlags -band 2) -eq 0) { $SelfMask = $SelfMask -bor $Mask }
            # Determine if the entry is inherited all the way down (not NoPropagateInherit)
            If (([Int32]$Rule.PropagationFlags -band 1) -eq 0) {
                # Determine if files (ObjectInherit) and folders (ContainerInherit) inherit it
                If (([Int32]$Rule.InheritanceFlags -band 2) -ne 0) { $FileMask = $FileMask -bor $Mask }
                If (([Int32]$Rule.InheritanceFlags -band 1) -ne 0) { $FolderMask = $FolderMask -bor $Mask }
            }
        }
        # Determine if the item itself lacks any of the rights
        If ($Self -eq $true -And ($SelfMask -band $Rights) -ne $Rights) { return $false }
        # Determine if the files or folders inside lack any of the rights
        If ($Children -eq $true -And (($FileMask -band $Rights) -ne $Rights -Or ($FolderMask -band $Rights) -ne $Rights)) { return $false }
        # Every right is granted; return true
        return $true
    }
    # METHODS: NewAllowRule static method
    static [System.Security.AccessControl.FileSystemAccessRule] NewAllowRule([String]$Sid,[Int64]$Rights,[String]$Inheritance,[String]$Propagation) {
        # Build an Allow entry for the SID
        return (New-Object -TypeName System.Security.AccessControl.FileSystemAccessRule -ArgumentList (New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList $Sid),([System.Security.AccessControl.FileSystemRights][Int32]$Rights),$Inheritance,$Propagation,"Allow")
    }
    # METHODS: SetDirectoryAccess method
    Hidden [Void] SetDirectoryAccess([String]$Path,[Object]$Acl) {
        # Write only the access list, never the owner: Set-Acl writes every section the object holds, and setting another account as owner needs a privilege the session may not have
        $Access = New-Object -TypeName System.Security.AccessControl.DirectorySecurity
        $Access.SetSecurityDescriptorSddlForm($Acl.GetSecurityDescriptorSddlForm([System.Security.AccessControl.AccessControlSections]::Access),[System.Security.AccessControl.AccessControlSections]::Access)
        Set-Acl -LiteralPath $Path -AclObject $Access -Confirm:$false -ErrorAction Stop
    }
    # METHODS: SetLabLayout method
    Hidden [String[]] SetLabLayout([String]$Path,[String]$Sid,[Boolean]$Apply) {
        # Return the changes the operator layout (D20) still needs, and make them if Apply is true: Mount admin-only, the operator's read and list on the lab folder, and the operator's Modify in the Builds folders with OWNER RIGHTS limited to Modify
        [System.Collections.Generic.List[String]] $Changes = @()
        [String] $Name = [OZOLabPrerequisites]::GetAccountName($Sid)
        # Set Mount; it comes first, so the operator's read access never reaches it
        [String] $Mount = Join-Path -Path $Path -ChildPath "Mount"
        # Determine if Mount exists and isn't admin-only with inheritance blocked
        If ((Test-Path -LiteralPath $Mount -PathType Container) -eq $true -And [OZOLabPrerequisites]::TestAdminOnlyAcl((Get-Acl -LiteralPath $Mount -ErrorAction Stop)) -eq $false) {
            # Mount isn't admin-only; determine if the change is to be made
            If ($Apply -eq $true) {
                # Determine if Mount isn't empty; the new ACL would be written to everything in it, which may be a mounted image
                If (@(Get-ChildItem -LiteralPath $Mount -Force -ErrorAction Stop).Count -gt 0) {
                    # Mount isn't empty; throw
                    throw ("'" + $Mount + "' isn't empty; an ISO customization may be running or may have been interrupted. Let it finish, or empty Mount, and run this script again")
                }
                # Mount is empty; make it admin-only, owned by Administrators
                Set-Acl -LiteralPath $Mount -AclObject ([OZOLabPrerequisites]::NewAdminOnlySecurity()) -Confirm:$false -ErrorAction Stop
            }
            $Changes.Add("make Mount admin-only")
        }
        # Determine if the operator can't read and list the lab folder and everything in it
        $Acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
        If ([OZOLabPrerequisites]::TestGrant($Acl,$Sid,[OZOLabPrerequisites]::ReadRights,$true,$true) -eq $false) {
            # Operator can't; determine if the change is to be made
            If ($Apply -eq $true) {
                # Add read and list for the folder and everything in it
                $Acl.AddAccessRule([OZOLabPrerequisites]::NewAllowRule($Sid,[OZOLabPrerequisites]::ReadRights,"ContainerInherit,ObjectInherit","None"))
                $this.SetDirectoryAccess($Path,$Acl)
            }
            $Changes.Add(("let " + $Name + " read the lab folder"))
        }
        # Iterate over the Builds folders that exist; a lab folder from an earlier version lacks the Linux ones
        ForEach ($Build in [OZOLabPrerequisites]::GetBuildFolders($Path,$true)) {
            # Read the folder's access list
            [String] $BuildPath = Join-Path -Path $Path -ChildPath $Build
            $Acl = Get-Acl -LiteralPath $BuildPath -ErrorAction Stop
            [Boolean] $Missing = $false
            # Determine if the operator can't create files and folders in the folder itself, and write its attributes, as File Explorer's New menu needs; no DELETE, so the folder can't be deleted or replaced (turning it into a junction in place is still possible, and is refused by the reparse-point walk in TestLabAcl; D22)
            If ([OZOLabPrerequisites]::TestGrant($Acl,$Sid,[OZOLabPrerequisites]::CreateRights,$true,$false) -eq $false) {
                # Operator can't; add those rights
                $Missing = $true
                $Acl.AddAccessRule([OZOLabPrerequisites]::NewAllowRule($Sid,[OZOLabPrerequisites]::CreateRights,"None","None"))
            }
            # Determine if the operator can't modify everything inside
            If ([OZOLabPrerequisites]::TestGrant($Acl,$Sid,[OZOLabPrerequisites]::ModifyRights,$false,$true) -eq $false) {
                # Operator can't; add Modify inside
                $Missing = $true
                $Acl.AddAccessRule([OZOLabPrerequisites]::NewAllowRule($Sid,[OZOLabPrerequisites]::ModifyRights,"ContainerInherit,ObjectInherit","InheritOnly"))
            }
            # Determine if OWNER RIGHTS isn't limited to Modify inside; without it, the owner of a file the operator creates could open up its permissions
            If ([OZOLabPrerequisites]::TestGrant($Acl,"S-1-3-4",[OZOLabPrerequisites]::ModifyRights,$false,$true) -eq $false) {
                # OWNER RIGHTS isn't limited; limit it to Modify
                $Missing = $true
                $Acl.AddAccessRule([OZOLabPrerequisites]::NewAllowRule("S-1-3-4",[OZOLabPrerequisites]::ModifyRights,"ContainerInherit,ObjectInherit","InheritOnly"))
            }
            # Determine if anything was missing
            If ($Missing -eq $true) {
                # Determine if the change is to be made
                If ($Apply -eq $true) {
                    # Write the folder's access list
                    $this.SetDirectoryAccess($BuildPath,$Acl)
                }
                $Changes.Add(("let " + $Name + " edit " + $Build))
            }
        }
        # Return the changes
        return $Changes.ToArray()
    }
    # METHODS: StepISOs method
    Hidden [Void] StepISOs([String]$Step,[Hashtable]$ISOs,[String]$Kind,[Boolean]$HashRequired) {
        # Determine if the lab folder is not ready
        [String] $LabStatus = $this.GetStatus("LabResources")
        If (@("Satisfied","Changed") -notcontains $LabStatus) {
            # Lab folder is not ready; determine if the LabResources step failed, for example because it refused an existing folder
            If ($LabStatus -eq "Failed") {
                # LabResources failed; record it as skipped, pointing at that step
                $this.AddResult($Step,"Skipped","The lab folder isn't ready: fix the problem the LabResources step reports, then run this script again.")
            } Else {
                # LabResources was declined; the release isn't there yet
                $this.AddResult($Step,"Skipped","The OZO Lab release must be extracted first.")
            }
            return
        }
        # Set the ISO folder and the lists of outcomes
        [String] $IsoDir = Join-Path -Path $this.Settings.LabPath -ChildPath "ISO"
        [System.Collections.Generic.List[String]] $Downloaded = @()
        [System.Collections.Generic.List[String]] $Present = @()
        [System.Collections.Generic.List[String]] $Problems = @()
        [Boolean] $Declined = $false
        # Iterate over the ISOs in name order
        ForEach ($Name in @($ISOs.Keys | Sort-Object)) {
            # Set the target path
            [String] $Target = Join-Path -Path $IsoDir -ChildPath $Name
            # Read the source: a URI, or a hashtable with Uri, which may be a list of URIs to try in order, and Sha256
            $Source = $ISOs[$Name]
            [String[]] $Uris = @()
            [String] $Sha256 = ""
            # Determine if the source is a dictionary
            If ($Source -is [System.Collections.IDictionary]) {
                # Source is a dictionary; read its Uri and Sha256
                $Uris = @(@($Source["Uri"]) | ForEach-Object { [String]$_ } | Where-Object { [String]::IsNullOrEmpty($_) -eq $false })
                $Sha256 = [String]$Source["Sha256"]
            } Else {
                # Source is a URI
                $Uris = @(@($Source) | ForEach-Object { [String]$_ } | Where-Object { [String]::IsNullOrEmpty($_) -eq $false })
            }
            # Determine if a hash is required and the source doesn't have a whole one
            If ($HashRequired -eq $true -And $Sha256 -notmatch '^[0-9a-fA-F]{64}$') {
                # Hash is missing or malformed; record the problem and go to the next ISO
                $Problems.Add(($Name + ": no valid SHA-256 hash; give one of 64 hexadecimal digits as Sha256"))
                continue
            }
            # Determine if the ISO is already there; check its hash when one is pinned, and never delete it
            If ((Test-Path -LiteralPath $Target -PathType Leaf) -eq $true) {
                # ISO is there; determine if a hash is pinned
                If ([String]::IsNullOrEmpty($Sha256) -eq $false) {
                    # Hash is pinned; compute the existing file's hash
                    [String] $Actual = ""
                    # Try to log the file's size and compute its hash; a file that another program has open can't be read
                    Try {
                        $this.ozoLogger.Write([OZOLabPrerequisites]::GetHashMessage(("existing " + $Name),(New-Object -TypeName System.IO.FileInfo -ArgumentList $this.Cmdlet.GetUnresolvedProviderPathFromPSPath($Target)).Length),"Information")
                        $Actual = (Get-FileHash -LiteralPath $Target -Algorithm SHA256 -ErrorAction Stop).Hash
                        # Success
                    } Catch {
                        # Failure; record the problem and go to the next ISO
                        $Problems.Add(($Name + ": unable to check the SHA-256 hash of the existing file (" + $_.Exception.Message + "); close any program that is using it"))
                        continue
                    }
                    # Determine if the hash doesn't match
                    If ($Actual -ne $Sha256) {
                        # Hash doesn't match; record the problem and go to the next ISO
                        $Problems.Add(($Name + ": the existing file has the SHA-256 hash " + $Actual + ", not " + $Sha256 + "; it may be incomplete or a different build. Replace it, or delete it so this script downloads it again"))
                        continue
                    }
                    # Hash matches; log
                    $this.ozoLogger.Write(("The SHA-256 hash of " + $Name + " matches."),"Information")
                }
                # ISO is present; record it and go to the next ISO
                $Present.Add($Name)
                continue
            }
            # Determine if the source has no URI
            If ($Uris.Count -eq 0) {
                # Source has no URI; record the problem and go to the next ISO
                $Problems.Add(($Name + ": no URI"))
                continue
            }
            # Determine if ShouldProcess confirms the download
            If ($this.Cmdlet.ShouldProcess($Target,("Download " + $Kind))) {
                # Log the download
                $this.ozoLogger.Write(("Downloading " + $Name + "; this can take a long time."),"Information")
                [System.Collections.Generic.List[String]] $Failures = @()
                # Iterate over the URIs in order, until one gives the ISO
                ForEach ($Uri in $Uris) {
                    # Try to download the ISO
                    Try {
                        # Download the ISO, checking its hash; record it and stop trying
                        $this.InvokeDownload($Uri,$Target,$Sha256)
                        $Downloaded.Add($Name)
                        $Failures.Clear()
                        # Success; stop at the first URI that works
                        break
                    } Catch {
                        # Failure; keep the reason, with the URI when there is more than one
                        [String] $Failure = $_.Exception.Message
                        # Determine if there is more than one URI; name the one that failed
                        If ($Uris.Count -gt 1) { $Failure = "'" + $Uri + "' (" + $Failure + ")" }
                        $Failures.Add($Failure)
                        # Determine if there is another URI to try
                        If ($Failures.Count -lt $Uris.Count) {
                            # There is another URI; warn and try it
                            $this.ozoLogger.Write(("Unable to download " + $Name + " from " + $Failure + "; trying the next address."),"Warning")
                        }
                    }
                }
                # Determine if every URI failed
                If ($Failures.Count -gt 0) {
                    # Every URI failed; record the problem
                    $Problems.Add(($Name + ": " + ($Failures -join "; ")))
                }
            } Else {
                # ShouldProcess does not confirm
                $Declined = $true
            }
        }
        # Determine if any ISO had a problem
        If ($Problems.Count -gt 0) {
            # ISOs had problems; record the failure
            $this.AddResult($Step,"Failed",("Problems with the " + $Kind + "s: " + ($Problems -join "; ") + ". Put the right ISOs into '" + $IsoDir + "' with these names, or run this script again."))
        # ElseIf determine if a download was declined
        } ElseIf ($Declined -eq $true) {
            # Download declined; record it as declined
            $this.AddResult($Step,"Declined",("Would download the " + $Kind + "s into '" + $IsoDir + "'."))
        # ElseIf determine if any ISO was downloaded
        } ElseIf ($Downloaded.Count -gt 0) {
            # ISOs downloaded; record the change
            $this.AddResult($Step,"Changed",("Downloaded " + ($Downloaded -join ", ") + "."))
        } Else {
            # All ISOs are present; record them as satisfied
            $this.AddResult($Step,"Satisfied",("The " + $Kind + "s are in '" + $IsoDir + "'."))
        }
    }
    # METHODS: FindDownloads method
    Hidden [PSCustomObject] FindDownloads() {
        # Set up the result; the problem says why there's no folder to use
        $Downloads = [PSCustomObject]@{ Directory = ""; Problem = "" }
        # Find the desktop account; ozo-lab-customize-isos and ozo-lab-create-vms use its Downloads folder too
        [String[]] $DesktopSids = $this.GetDesktopSids()
        # Determine if there are several desktop accounts; never guess whose Downloads folder to use
        If ($DesktopSids.Count -gt 1) {
            # Several accounts; set the problem, naming each, and return
            $Downloads.Problem = "File Explorer runs as more than one account in this session (" + (@($DesktopSids | ForEach-Object { [OZOLabPrerequisites]::GetAccountName($_) + " (" + $_ + ")" }) -join " and ") + "), so the script can't tell whose Downloads folder they're in."
            return $Downloads
        # ElseIf determine if no account was found
        } ElseIf ($DesktopSids.Count -eq 0) {
            # No account was found; set the problem and return
            $Downloads.Problem = "the script can't tell which account is signed in to the desktop, so it doesn't know whose Downloads folder they're in."
            return $Downloads
        }
        # Determine if the desktop account is the account running the script
        If ($DesktopSids[0] -eq $this.CurrentUserSid) {
            # Desktop account is the running account; use its Downloads folder, where the default paths already are
            $Downloads.Directory = (Join-Path -Path $Env:UserProfile -ChildPath "Downloads")
            return $Downloads
        }
        # Desktop account is another account; find its profile
        [String] $AccountName = [OZOLabPrerequisites]::GetAccountName($DesktopSids[0])
        [String] $ProfilePath = [OZOLabPrerequisites]::GetProfilePath($DesktopSids[0])
        # Determine if the profile wasn't found
        If ([String]::IsNullOrEmpty($ProfilePath) -eq $true) {
            # Profile wasn't found; set the problem and return
            $Downloads.Problem = "the script can't find the profile of " + $AccountName + ", who is signed in to this desktop."
            return $Downloads
        }
        # Set the Downloads folder; treat it as unusable until checked
        $Downloads.Directory = [System.IO.Path]::Combine($ProfilePath,"Downloads")
        [Boolean] $Usable = $false
        # Try to determine if it's a link; GetAttributes reads a link itself and never follows it, unlike Test-Path
        Try {
            $Usable = (([System.IO.File]::GetAttributes($Downloads.Directory) -band [System.IO.FileAttributes]::ReparsePoint) -eq 0)
            # Success
        } Catch {
            # Failure; it doesn't exist or can't be read
            $Usable = $false
        }
        # Determine if the Downloads folder can't be used
        If ($Usable -eq $false) {
            # Downloads folder can't be used; don't look inside, because a link in another account's profile could lead this elevated session to a network share (PaulBlart)
            $Downloads.Problem = "'" + $Downloads.Directory + "', the Downloads folder of " + $AccountName + ", who is signed in to this desktop, doesn't exist, can't be read or is a link."
            return $Downloads
        }
        # Downloads folder can be used; log whose it is, and name it in the summary
        $this.DownloadsName = "the Downloads folder of " + $AccountName
        $this.ozoLogger.Write(("Looking for the custom ISOs in '" + $Downloads.Directory + "', the Downloads folder of " + $AccountName + ", who is signed in to this desktop."),"Information")
        return $Downloads
    }
    # METHODS: GetProfilePath static method
    static [String] GetProfilePath([String]$Sid) {
        # Try to find the account's profile; GetDesktopSids checked that the SID is safe in the filter
        Try {
            $UserProfiles = @(Get-CimInstance -ClassName Win32_UserProfile -Filter ("SID='" + $Sid + "'") -ErrorAction Stop)
            # Determine if there's a profile
            If ($UserProfiles.Count -gt 0) {
                # There's a profile; return its path
                return [String]$UserProfiles[0].LocalPath
            }
            # Success
        } Catch {
            # Failure; return an empty string, and the caller warns
            return ""
        }
        # No profile; return an empty string, and the caller warns
        return ""
    }
    # METHODS: StepCustomISOs method
    Hidden [Void] StepCustomISOs() {
        # Set the step name and the ISOs' paths
        [String] $Step = "CustomISOs"
        [String[]] $Paths = $this.Settings.CustomISOPaths
        # Determine if -CustomISOPaths was not given
        If ($this.CustomISOPathsBound -eq $false) {
            # -CustomISOPaths was not given; find the Downloads folder of the account signed in to the desktop
            $Downloads = $this.FindDownloads()
            # Determine if the Downloads folder is unknown or can't be used
            If ([String]::IsNullOrEmpty($Downloads.Problem) -eq $false) {
                # Downloads folder is unknown or can't be used; warn, record the step as satisfied, as for missing ISOs, and return
                $this.CustomISOsUnchecked = $true
                $this.ozoLogger.Write(("Unable to check for the custom ISOs: " + $Downloads.Problem + " To check for them anyway, run this script again and give their paths with -CustomISOPaths."),"Warning")
                $this.AddResult($Step,"Satisfied","The custom ISOs weren't checked, because the script can't tell which Downloads folder they're in or can't use it. You need only the ISOs for the lab you're building.")
                return
            }
            # Downloads folder can be used; look for the default ISOs there
            $Paths = @($Paths | ForEach-Object { [System.IO.Path]::Combine($Downloads.Directory,[System.IO.Path]::GetFileName($_)) })
        }
        # Find the missing ISOs
        [String[]] $Missing = @($Paths | Where-Object { (Test-Path -LiteralPath $_ -PathType Leaf) -eq $false })
        # Determine if any ISO is missing
        If ($Missing.Count -eq 0) {
            # ISOs are present; record them as satisfied
            $this.AddResult($Step,"Satisfied","The custom ISOs are present.")
        # ElseIf determine if -CustomISOPaths was given
        } ElseIf ($this.CustomISOPathsBound -eq $true) {
            # -CustomISOPaths was given, so the operator asked for these ISOs; record the failure
            $this.AddResult($Step,"Failed",("Missing the custom ISOs " + ($Missing -join ", ") + ". Get them from whoever built them with ozo-lab-customize-isos, put them there or pass -CustomISOPaths, and run this script again."))
        } Else {
            # -CustomISOPaths was not given, and the operator may be building only one lab; sort the missing ISOs by lab
            [System.Collections.Generic.List[String]] $Lists = @()
            # Iterate over the labs
            ForEach ($Lab in @(@{ Name = "the Active Directory lab"; Prefix = "OZO-AD-Lab-" },@{ Name = "the Linux lab"; Prefix = "OZO-Linux-Lab-" })) {
                # Find this lab's missing ISOs, by the start of their names
                [String[]] $LabMissing = @($Missing | Where-Object { (Split-Path -Path $_ -Leaf).StartsWith($Lab.Prefix,[StringComparison]::OrdinalIgnoreCase) })
                # Determine if any is missing
                If ($LabMissing.Count -gt 0) {
                    # ISOs are missing; keep the lab for the summary, and list its ISOs
                    $this.MissingISOLabs.Add($Lab.Name)
                    $Lists.Add(("for " + $Lab.Name + ": " + [OZOLabPrerequisites]::JoinNames($LabMissing)))
                }
            }
            # Warn about the missing ISOs, and record the step as satisfied
            $this.ozoLogger.Write(("Missing custom ISOs " + ($Lists -join "; ") + ". You need only the ISOs for the lab you're building. ozo-lab-customize-isos makes them: run it on a computer prepared with -Customization, or get the ISOs from whoever did, and put them there."),"Warning")
            $this.AddResult($Step,"Satisfied",("Custom ISOs are missing for " + [OZOLabPrerequisites]::JoinNames($this.MissingISOLabs) + ". You need only the ISOs for the lab you're building."))
        }
    }
    # METHODS: StepNetwork method
    Hidden [Void] StepNetwork() {
        # Set the step name
        [String] $Step = "Network"
        # Determine if a restart is pending; Hyper-V isn't running until then
        If ($this.RestartPending -eq $true) {
            # Restart is pending; record it as skipped and return
            $this.AddResult($Step,"Skipped","The lab network is created after the restart.")
            return
        }
        # Determine if the feature is not ready
        If (@("Satisfied","Changed") -notcontains $this.GetStatus("Feature")) {
            # Feature is not ready; record it as skipped and return
            $this.AddResult($Step,"Skipped","Hyper-V must be enabled first.")
            return
        }
        # Try to check and create the switch, host address and NAT
        Try {
            # Get the Hyper-V Virtual Machine Management service (vmms)
            $Service = Get-Service -Name "vmms" -ErrorAction Stop
            # Determine if the service is not running
            If ([String]$Service.Status -ne "Running") {
                # Service is not running; record the failure and return
                $this.AddResult($Step,"Failed",("The Hyper-V Virtual Machine Management service (vmms) is " + [String]$Service.Status + ". Restart the computer, or start the service, and run this script again."))
                return
            }
            # Get the computer system, to read HypervisorPresent
            $ComputerSystem = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
            # Determine if the hypervisor is not running; the feature can be Enabled while virtualization is off in the firmware, or on a VM without nested virtualization
            If ([Boolean]$ComputerSystem.HypervisorPresent -ne $true) {
                # Hypervisor is not running; record the failure and return
                $this.AddResult($Step,"Failed","Hyper-V is enabled, but the hypervisor isn't running. Turn on virtualization in the firmware (or nested virtualization, on a VM), restart, and run this script again.")
                return
            }
            # Read the switches and NATs, and resolve which to use
            $Switches = @(Get-VMSwitch -ErrorAction Stop | ForEach-Object { [PSCustomObject]@{ Name = [String]$_.Name; SwitchType = [String]$_.SwitchType } })
            $Nats = @(Get-NetNat -ErrorAction Stop | ForEach-Object { [PSCustomObject]@{ Name = [String]$_.Name; Prefix = [String]$_.InternalIPInterfaceAddressPrefix } })
            # Set the switch name only if one was given, so that the fallback applies otherwise
            [String] $Explicit = ""
            # Determine if a switch name was given
            If ($this.SwitchNameBound -eq $true) {
                # Name given; use it exactly
                $Explicit = $this.Settings.InternalSwitchName
            }
            # Set the NAT prefix and resolve the plan
            [String] $Prefix = $this.Settings.Subnet + "/" + $this.Settings.PrefixLength
            $Plan = [OZOLabPrerequisites]::ResolveNetwork($Explicit,$Switches,$Nats,$Prefix,$this.DefaultSwitchName,$this.LegacySwitchName)
            # Determine if the plan has an error
            If ([String]::IsNullOrEmpty($Plan.Error) -eq $false) {
                # Plan has an error; record the failure and return
                $this.AddResult($Step,"Failed",$Plan.Error)
                return
            }
            # Iterate over the plan's notes; log each
            ForEach ($Note in $Plan.Notes) {
                $this.ozoLogger.Write($Note,"Information")
            }
            # Set up the lists of changes made and changes declined
            [System.Collections.Generic.List[String]] $Changes = @()
            [System.Collections.Generic.List[String]] $Would = @()
            # Determine if the switch must be created
            If ($Plan.SwitchExists -eq $false) {
                # Determine if ShouldProcess confirms creating it
                If ($this.Cmdlet.ShouldProcess($Plan.SwitchName,"Create internal Hyper-V switch")) {
                    # ShouldProcess confirms; create the switch
                    $null = New-VMSwitch -Name $Plan.SwitchName -SwitchType Internal -Confirm:$false -ErrorAction Stop
                    $Changes.Add(("created the switch '" + $Plan.SwitchName + "'"))
                } Else {
                    # ShouldProcess does not confirm
                    $Would.Add(("create the switch '" + $Plan.SwitchName + "'"))
                }
            }
            # Determine if the switch exists now; set the host address on its adapter, even when the switch already existed
            If ($Would.Count -eq 0) {
                # Switch exists; find its host adapter
                [String] $AdapterName = "vEthernet (" + $Plan.SwitchName + ")"
                $Adapter = @(Get-NetAdapter -ErrorAction Stop | Where-Object { $_.Name -eq $AdapterName })
                # Determine if the adapter is missing
                If ($Adapter.Count -eq 0) {
                    # Adapter is missing; record the failure and return
                    $this.AddResult($Step,"Failed",("The host adapter '" + $AdapterName + "' was not found."))
                    return
                }
                # Find the lab address on this adapter and on any other
                [Int32] $Index = $Adapter[0].ifIndex
                $Addresses = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction Stop | Where-Object { $_.IPAddress -eq $this.Settings.InternalIP })
                $OnAdapter = @($Addresses | Where-Object { $_.InterfaceIndex -eq $Index })
                $Elsewhere = @($Addresses | Where-Object { $_.InterfaceIndex -ne $Index })
                # Determine if the address is on the adapter
                If ($OnAdapter.Count -gt 0) {
                    # Address is on the adapter; determine if its prefix length is wrong
                    If ([Int32]$OnAdapter[0].PrefixLength -ne $this.Settings.PrefixLength) {
                        # Prefix length is wrong; record the failure and return
                        $this.AddResult($Step,"Failed",($this.Settings.InternalIP + " is on '" + $AdapterName + "' with prefix length " + $OnAdapter[0].PrefixLength + ", not " + $this.Settings.PrefixLength + ". Correct it, and run this script again."))
                        return
                    }
                # ElseIf determine if another adapter uses the address
                } ElseIf ($Elsewhere.Count -gt 0) {
                    # Another adapter uses the address; record the failure and return
                    $this.AddResult($Step,"Failed",($this.Settings.InternalIP + " is already used by another adapter (interface index " + $Elsewhere[0].InterfaceIndex + ")."))
                    return
                # ElseIf determine if ShouldProcess confirms setting the address
                } ElseIf ($this.Cmdlet.ShouldProcess($AdapterName,("Set the address " + $this.Settings.InternalIP + "/" + $this.Settings.PrefixLength))) {
                    # ShouldProcess confirms; set the address
                    $null = New-NetIPAddress -IPAddress $this.Settings.InternalIP -PrefixLength $this.Settings.PrefixLength -InterfaceIndex $Index -Confirm:$false -ErrorAction Stop
                    $Changes.Add(("set " + $this.Settings.InternalIP + "/" + $this.Settings.PrefixLength + " on '" + $AdapterName + "'"))
                } Else {
                    # ShouldProcess does not confirm
                    $Would.Add(("set " + $this.Settings.InternalIP + "/" + $this.Settings.PrefixLength + " on '" + $AdapterName + "'"))
                }
            } Else {
                # Switch would be created; the address would be set on its adapter
                $Would.Add(("set " + $this.Settings.InternalIP + "/" + $this.Settings.PrefixLength + " on the new switch's adapter"))
            }
            # Determine if the NAT must be created
            If ($Plan.NatExists -eq $false) {
                # Determine if ShouldProcess confirms creating it
                If ($this.Cmdlet.ShouldProcess($Plan.NatName,("Create NAT for " + $Prefix))) {
                    # Try to create the NAT; Windows has historically allowed one NAT per host
                    Try {
                        $null = New-NetNat -Name $Plan.NatName -InternalIPInterfaceAddressPrefix $Prefix -Confirm:$false -ErrorAction Stop
                        $Changes.Add(("created the NAT '" + $Plan.NatName + "'"))
                        # Success
                    } Catch {
                        # Failure; record it, naming any other NATs, and return
                        [String] $Foreign = ""
                        # Determine if other NATs exist
                        If ($Plan.ForeignNats.Count -gt 0) {
                            # Other NATs exist; name them
                            $Foreign = " Other NATs on this host: " + ($Plan.ForeignNats -join ", ") + "; Windows may allow only one."
                        }
                        $this.AddResult($Step,"Failed",("Unable to create the NAT '" + $Plan.NatName + "' (" + $_.Exception.Message + ")." + $Foreign))
                        return
                    }
                } Else {
                    # ShouldProcess does not confirm
                    $Would.Add(("create the NAT '" + $Plan.NatName + "'"))
                }
            }
            # Determine if any change was declined
            If ($Would.Count -gt 0) {
                # Changes declined; record them as declined
                $this.AddResult($Step,"Declined",("Would " + ($Would -join ", ") + "."))
            # ElseIf determine if anything changed
            } ElseIf ($Changes.Count -gt 0) {
                # Changes made; record them
                $this.AddResult($Step,"Changed",(("Switch '" + $Plan.SwitchName + "': ") + ($Changes -join ", ") + "."))
            } Else {
                # Everything is in place; record it as satisfied
                $this.AddResult($Step,"Satisfied",("The switch '" + $Plan.SwitchName + "', the address " + $this.Settings.InternalIP + "/" + $this.Settings.PrefixLength + " and the NAT '" + $Plan.NatName + "' for " + $Prefix + " are in place."))
            }
            # Success
        } Catch {
            # Failure; record it, with the sign-out hint
            $this.AddResult($Step,"Failed",("Unable to set up the lab network (" + $_.Exception.Message + "). If you were just added to Hyper-V Administrators, sign out and back in, and run this script again."))
        }
    }
    # METHODS: ResolveNetwork static method
    static [PSCustomObject] ResolveNetwork([String]$Explicit,[Object[]]$Switches,[Object[]]$Nats,[String]$Prefix,[String]$DefaultName,[String]$LegacyName) {
        # Set up the plan
        $Plan = [PSCustomObject]@{
            SwitchName   = $DefaultName
            SwitchExists = $false
            NatName      = $DefaultName
            NatExists    = $false
            ForeignNats  = [String[]]@()
            Notes        = [String[]]@()
            Error        = ""
        }
        # Set the names of the existing switches
        [String[]] $SwitchNames = @($Switches | ForEach-Object { $_.Name })
        # Determine if a switch name was given
        If ([String]::IsNullOrEmpty($Explicit) -eq $false) {
            # Name given; use it exactly, without the fallback
            $Plan.SwitchName = $Explicit
        } Else {
            # No name given; find which of the default and legacy switches exist
            [Boolean] $HasDefault = ($SwitchNames -contains $DefaultName)
            [Boolean] $HasLegacy = ($SwitchNames -contains $LegacyName)
            # Determine if both switches exist
            If ($HasDefault -eq $true -And $HasLegacy -eq $true) {
                # Both switches exist; set the error and return
                $Plan.Error = ("Both '" + $DefaultName + "' and '" + $LegacyName + "' switches exist. Choose one with -InternalSwitchName.")
                return $Plan
            # ElseIf determine if only the legacy switch exists
            } ElseIf ($HasLegacy -eq $true) {
                # Only the legacy switch exists; use it and note why
                $Plan.SwitchName = $LegacyName
                $Plan.Notes += ("Using the existing switch '" + $LegacyName + "' from an earlier version of the lab.")
            }
        }
        # Find the chosen switch
        $Existing = @($Switches | Where-Object { $_.Name -eq $Plan.SwitchName })
        # Determine if the switch exists
        If ($Existing.Count -gt 0) {
            # Switch exists; note it
            $Plan.SwitchExists = $true
            # Determine if the switch is not internal
            If ([String]$Existing[0].SwitchType -ne "Internal") {
                # Switch is not internal; set the error and return
                $Plan.Error = ("The switch '" + $Plan.SwitchName + "' is " + [String]$Existing[0].SwitchType + ", not Internal. Choose another name with -InternalSwitchName.")
                return $Plan
            }
        }
        # Determine if a NAT already covers the prefix; reuse it whatever its name
        $ByPrefix = @($Nats | Where-Object { $_.Prefix -eq $Prefix })
        If ($ByPrefix.Count -gt 0) {
            # NAT covers the prefix; reuse it and return
            $Plan.NatName = $ByPrefix[0].Name
            $Plan.NatExists = $true
            return $Plan
        }
        # No NAT covers the prefix; name the new one after the switch, unless a NAT of that name has another prefix
        $Plan.NatName = $Plan.SwitchName
        $ByName = @($Nats | Where-Object { $_.Name -eq $Plan.NatName })
        # Determine if a NAT of that name has another prefix
        If ($ByName.Count -gt 0) {
            # NAT name is taken; set the error and return
            $Plan.Error = ("The NAT '" + $Plan.NatName + "' exists with the prefix " + $ByName[0].Prefix + ", not " + $Prefix + ". Remove it with Remove-NetNat, or pass -Subnet and -PrefixLength to match.")
            return $Plan
        }
        # No NAT conflicts; list the other NATs, in case Windows refuses a second one, and return
        $Plan.ForeignNats = [String[]]@($Nats | ForEach-Object { $_.Name + " (" + $_.Prefix + ")" })
        return $Plan
    }
    # METHODS: TestOtherPendingRestart method
    Hidden [Void] TestOtherPendingRestart() {
        # Determine if the restart is already pending
        If ($this.RestartPending -eq $true) {
            # Restart is already pending; return
            return
        }
        # Determine if Windows servicing or Windows Update reports a pending restart; warn only, because these machine-wide keys are set by unrelated servicing
        If ($this.TestPendingRestartKey() -eq $true) {
            # Restart is pending; warn
            $this.ozoLogger.Write("Windows reports a pending restart from other updates. If a later step misbehaves, restart and run this script again.","Warning")
        }
    }
    # METHODS: TestPendingRestartKey method
    Hidden [Boolean] TestPendingRestartKey() {
        # Iterate over the Component Based Servicing and Windows Update pending-restart keys
        ForEach ($Key in @("HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending","HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired")) {
            # Determine if the key exists; a key that can't be read counts as absent, because this check only warns
            If ($null -ne (Get-Item -LiteralPath $Key -ErrorAction SilentlyContinue)) {
                # Key exists; return true
                return $true
            }
        }
        # No key exists; return false
        return $false
    }
    # METHODS: OfferRestart method
    Hidden [Void] OfferRestart() {
        # Log what happens next
        $this.ozoLogger.Write(("A restart is needed. After the restart, run this command again to finish: " + $this.RerunCommand),"Warning")
        # Determine if -WhatIf is used; never prompt or restart then
        If ($this.WhatIfMode -eq $true) {
            # -WhatIf is used; return
            return
        }
        # Determine if the session can't prompt; Get-OZOUserInteractive is true under -NonInteractive, where Read-Host fails
        If ($this.NonInteractive -eq $true) {
            # Session can't prompt; log what to do and return
            $this.ozoLogger.Write("Restart when you're ready, then run the command above.","Information")
            return
        }
        # Ask whether to restart now
        $this.ozoLogger.Write("Restart now?","Information")
        [String] $Answer = ""
        # Try to read the answer
        Try {
            $Answer = Get-OZOYesNo
            # Success
        } Catch {
            # Failure; log it, and treat it as no answer
            $this.ozoLogger.Write(("Unable to ask about the restart (" + $_.Exception.Message + ")."),"Information")
        }
        # Determine if the answer is yes and ShouldProcess confirms
        If ($Answer -eq "y" -And $this.Cmdlet.ShouldProcess($Env:COMPUTERNAME,"Restart the computer")) {
            # Try to restart
            Try {
                Restart-Computer -Confirm:$false -ErrorAction Stop
                # Success
            } Catch {
                # Failure; log it
                $this.ozoLogger.Write(("Unable to restart (" + $_.Exception.Message + "). Restart manually."),"Error")
            }
        } Else {
            # Answer is no, or ShouldProcess does not confirm; log what to do
            $this.ozoLogger.Write("Restart when you're ready, then run the command above.","Information")
        }
    }
    # METHODS: AddSummary method
    Hidden [Void] AddSummary() {
        # Collect the failed and declined steps
        [String[]] $Failed = @($this.Results | Where-Object { $_.Status -eq "Failed" } | ForEach-Object { $_.Step })
        [String[]] $Declined = @($this.Results | Where-Object { $_.Status -eq "Declined" } | ForEach-Object { $_.Step })
        # Set the status and the next step for the Installation mode
        [String] $Ready = "All prerequisites are satisfied. "
        [String] $CreateVMs = "create the lab VMs: run ozo-lab-create-vms -AD for the Active Directory lab, ozo-lab-create-vms -Linux for the Linux lab, or ozo-lab-create-vms for both; see https://onezeroone.dev/ozo-lab-part-iii-create-the-virtual-machines/ ."
        [String] $Next = "Next, " + $CreateVMs
        # Determine if the custom ISOs weren't checked; StepCustomISOs only warns about that
        If ($this.CustomISOsUnchecked -eq $true) {
            # ISOs weren't checked; say so, and point to them before creating the VMs
            $Ready = "All prerequisites are satisfied, but the script couldn't check for the custom ISOs. "
            $Next = "Next, make sure you have the custom ISOs for the lab you're building (ozo-lab-customize-isos makes them), then " + $CreateVMs
        # ElseIf determine if any lab's custom ISOs are missing; StepCustomISOs only warns about them
        } ElseIf ($this.MissingISOLabs.Count -gt 0) {
            # ISOs are missing; say so, and point to making them before creating the VMs
            $Ready = "All prerequisites are satisfied, but custom ISOs are missing for " + [OZOLabPrerequisites]::JoinNames($this.MissingISOLabs) + ". "
            $Next = "Next, for any of these labs that you're building, make the missing ISOs with ozo-lab-customize-isos (or get them from whoever did) and put them in " + $this.DownloadsName + ", then " + $CreateVMs
        }
        # Determine if the mode is Customization
        If ($this.Mode -eq "Customization") {
            # Mode is Customization; point to the ISO customization and the hand-over
            $Next = "Next, run ozo-lab-customize-isos to build the custom ISOs, then hand them to whoever installs the lab; see https://onezeroone.dev/ozo-lab-part-ii-customize-the-installer-isos/ ."
        }
        # Set the removal note for the Hyper-V Administrators membership
        [String] $RemovalNote = ""
        # Determine if there is a removal command
        If ([String]::IsNullOrEmpty($this.GroupRemovalCommand) -eq $false) {
            # Removal command is set; add it to the summary
            $RemovalNote = " To remove " + $this.TargetName + " from Hyper-V Administrators later, run from an elevated PowerShell: " + $this.GroupRemovalCommand
        }
        # Determine if any step failed
        If ($Failed.Count -gt 0) {
            # Steps failed; list them
            [String] $Message = "Not all prerequisites are satisfied. Failed: " + ($Failed -join ", ") + "."
            # Determine if a restart is also pending
            If ($this.RestartPending -eq $true) {
                # Restart is pending too; add the rerun command
                $Message += " A restart is also needed; afterwards, run: " + $this.RerunCommand
            }
            # Record the summary as failed
            $this.AddResult("Summary","Failed",($Message + $RemovalNote))
        # ElseIf determine if a restart is pending
        } ElseIf ($this.RestartPending -eq $true) {
            # Restart is pending; record the rerun command
            $this.AddResult("Summary","RestartRequired",("Restart, then run this command again to finish: " + $this.RerunCommand + $RemovalNote))
        # ElseIf determine if any step was declined
        } ElseIf ($Declined.Count -gt 0) {
            # Steps declined; list them
            $this.AddResult("Summary","Declined",("Nothing was changed for: " + ($Declined -join ", ") + "." + $RemovalNote))
        } Else {
            # Everything is satisfied; point to the next step
            $this.AddResult("Summary","Satisfied",($Ready + $Next + $RemovalNote))
        }
    }
    # METHODS: TestNonInteractive static method
    static [Boolean] TestNonInteractive([String[]]$Arguments) {
        # Return true if PowerShell was started with -NonInteractive, or an abbreviation of it such as -noni
        return (@($Arguments | Where-Object { $_ -match '^[-/]noni' }).Count -gt 0)
    }
    # METHODS: GetExitCode static method
    static [Int32] GetExitCode([Object[]]$Results) {
        # Set the statuses of every result
        [String[]] $Statuses = @($Results | ForEach-Object { [String]$_.Status })
        # Determine if any step failed
        If ($Statuses -contains "Failed") {
            # Step failed; return 1
            return 1
        # ElseIf determine if a restart is needed
        } ElseIf ($Statuses -contains "RestartRequired") {
            # Restart is needed; return 3010 (ERROR_SUCCESS_REBOOT_REQUIRED)
            return 3010
        }
        # Every step is satisfied, changed, declined or skipped; return 0
        return 0
    }
    # METHODS: GetHashMessage static method
    static [String] GetHashMessage([String]$What,[Int64]$Length) {
        # Set the culture that formats the size, so it reads the same on every computer
        [System.Globalization.CultureInfo] $Culture = [System.Globalization.CultureInfo]::InvariantCulture
        # Set the size in KB; a larger file gets MB or GB below
        [String] $Size = [Math]::Ceiling($Length / 1KB).ToString("0",$Culture) + " KB"
        # Determine if the file is at least 1 GB
        If ($Length -ge 1GB) {
            # File is at least 1 GB; set the size in GB
            $Size = ($Length / 1GB).ToString("0.0",$Culture) + " GB"
        # ElseIf determine if the file is at least 1 MB
        } ElseIf ($Length -ge 1MB) {
            # File is at least 1 MB; set the size in MB
            $Size = ($Length / 1MB).ToString("0",$Culture) + " MB"
        }
        # Set the message
        [String] $Message = "Checking the SHA-256 hash of the " + $What + " (" + $Size + ")"
        # Determine if the file is at least 4 GB, as the Windows ISOs are; hashing one can take a minute or two
        If ($Length -ge 4GB) {
            # File is at least 4 GB; say that it can take a while
            $Message += "; this can take a minute or two"
        }
        # Return the message
        return ($Message + ".")
    }
    # METHODS: BuildRerunCommand static method
    static [String] BuildRerunCommand([String]$CommandText,[String]$Mode,[System.Collections.IDictionary]$Bound) {
        # Set the parameters that are never repeated: common parameters, the mode switches, and -EvaluationISOs and -LinuxISOs, which are hashtables
        [String[]] $Skip = @("Verbose","Debug","ErrorAction","WarningAction","InformationAction","ProgressAction","ErrorVariable","WarningVariable","InformationVariable","OutVariable","OutBuffer","PipelineVariable","WhatIf","Confirm","Customization","Installation","EvaluationISOs","LinuxISOs")
        # Start with the command and the mode switch
        [System.Collections.Generic.List[String]] $Parts = @()
        $Parts.Add($CommandText)
        $Parts.Add(("-" + $Mode))
        # Iterate over the bound parameters in name order
        ForEach ($Name in @($Bound.Keys | Sort-Object)) {
            # Determine if the parameter is skipped
            If ($Skip -contains $Name) {
                # Parameter is skipped; go to the next one
                continue
            }
            # Set the value
            $Value = $Bound[$Name]
            # Determine if the value is a switch
            If ($Value -is [System.Management.Automation.SwitchParameter]) {
                # Value is a switch; determine if it is present
                If ($Value.IsPresent -eq $true) {
                    # Switch is present; add it
                    $Parts.Add(("-" + $Name))
                }
            # ElseIf determine if the value is an integer
            } ElseIf ($Value -is [Int32]) {
                # Value is an integer; add it as is
                $Parts.Add(("-" + $Name + " " + $Value))
            # ElseIf determine if the value is an array
            } ElseIf ($Value -is [System.Array]) {
                # Value is an array; quote each element and join them with commas
                $Parts.Add(("-" + $Name + " " + (@($Value | ForEach-Object { [OZOLabPrerequisites]::QuoteArgument([String]$_) }) -join ",")))
            } Else {
                # Value is text; quote it
                $Parts.Add(("-" + $Name + " " + [OZOLabPrerequisites]::QuoteArgument([String]$Value)))
            }
        }
        # Join the parts
        [String] $Command = $Parts -join " "
        # Iterate over the hashtable parameters; they can't be repeated as text
        ForEach ($Name in @("EvaluationISOs","LinuxISOs")) {
            # Determine if the parameter was given
            If (@($Bound.Keys) -contains $Name) {
                # Parameter was given; add a placeholder for it
                $Command += (" -" + $Name + " <the same hashtable as before>")
            }
        }
        # Return
        return $Command
    }
    # METHODS: QuoteArgument static method
    static [String] QuoteArgument([String]$Value) {
        # Set the value to quote
        [String] $Quoted = $Value
        # Iterate over the single-quote characters, including the typographic ones PowerShell also accepts; double each
        ForEach ($Quote in @([String][Char]0x27,[String][Char]0x2018,[String][Char]0x2019,[String][Char]0x201A,[String][Char]0x201B)) {
            $Quoted = $Quoted.Replace($Quote,($Quote + $Quote))
        }
        # Wrap the value in single quotes and return it
        return ("'" + $Quoted + "'")
    }
    # METHODS: NewAdminOnlySecurity static method
    static [System.Security.AccessControl.DirectorySecurity] NewAdminOnlySecurity() {
        # Build a protected ACL owned by Administrators that gives Administrators and SYSTEM full control; set up the security object and the two SIDs
        $Security = New-Object -TypeName System.Security.AccessControl.DirectorySecurity
        $Administrators = New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList "S-1-5-32-544"
        $System = New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList "S-1-5-18"
        # Make Administrators the owner and block inheritance
        $Security.SetOwner($Administrators)
        $Security.SetAccessRuleProtection($true,$false)
        # Iterate over Administrators and SYSTEM; give each full control
        ForEach ($Sid in @($Administrators,$System)) {
            $Security.AddAccessRule((New-Object -TypeName System.Security.AccessControl.FileSystemAccessRule -ArgumentList $Sid,"FullControl","ContainerInherit,ObjectInherit","None","Allow"))
        }
        # Return
        return $Security
    }
    # METHODS: TestTrustedOwner static method
    static [Boolean] TestTrustedOwner([Object]$Acl) {
        # Return true when the owner is Administrators or SYSTEM
        return (@("S-1-5-32-544","S-1-5-18") -contains [String]$Acl.GetOwner([System.Security.Principal.SecurityIdentifier]).Value)
    }
    # METHODS: SetAdministratorsOwner method
    Hidden [Void] SetAdministratorsOwner([String]$Path) {
        # Make Administrators the owner of a folder and everything in it; the elevated account's own files are otherwise owned by that account
        $Administrators = New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList "S-1-5-32-544"
        # Iterate over the folder and everything in it; make Administrators the owner of each
        ForEach ($ItemPath in @(@($Path) + @(Get-ChildItem -LiteralPath $Path -Recurse -Force -ErrorAction Stop | ForEach-Object { $_.FullName }))) {
            $Acl = Get-Acl -LiteralPath $ItemPath -ErrorAction Stop
            $Acl.SetOwner($Administrators)
            Set-Acl -LiteralPath $ItemPath -AclObject $Acl -Confirm:$false -ErrorAction Stop
        }
    }
    # METHODS: TestAdminOnlyAcl static method
    static [Boolean] TestAdminOnlyAcl([Object]$Acl) {
        # Determine if inheritance is not blocked
        If ([Boolean]$Acl.AreAccessRulesProtected -eq $false) {
            # Inheritance isn't blocked; return false
            return $false
        }
        # Iterate over the rules; determine if any names someone other than Administrators or SYSTEM
        ForEach ($Rule in @($Acl.GetAccessRules($true,$true,[System.Security.Principal.SecurityIdentifier]))) {
            # Determine if the rule names someone else
            If (@("S-1-5-32-544","S-1-5-18") -notcontains $Rule.IdentityReference.Value) {
                # Rule names someone else; return false
                return $false
            }
        }
        # Only Administrators and SYSTEM have access; return true
        return $true
    }
    # METHODS: NewSecureDirectory method
    Hidden [Void] NewSecureDirectory([String]$Path) {
        # Create the folder with the admin-only ACL in one step, so it is never open to other accounts; it must not exist yet
        [OZOLabPrerequisites]::NewDirectoryWithSecurity($Path,[OZOLabPrerequisites]::NewAdminOnlySecurity())
        # Read the folder's owner and access control list
        $Acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
        [String] $Owner = [String]$Acl.GetOwner([System.Security.Principal.SecurityIdentifier]).Value
        # Determine if the folder isn't owned by Administrators, SYSTEM or the running account, or isn't admin-only; then another account created it first
        If (([OZOLabPrerequisites]::TestTrustedOwner($Acl) -eq $false -And $Owner -ne $this.CurrentUserSid) -Or [OZOLabPrerequisites]::TestAdminOnlyAcl($Acl) -eq $false) {
            # Folder isn't this run's; throw
            throw ("'" + $Path + "' was created or changed by another account while this script was creating it.")
        }
        # Determine if anything appeared in the folder
        If (@(Get-ChildItem -LiteralPath $Path -Force -ErrorAction Stop).Count -gt 0) {
            # Folder was changed; throw
            throw ("'" + $Path + "' was changed by another process while it was being created.")
        }
    }
    # METHODS: NewDirectoryWithSecurity static method
    static [Void] NewDirectoryWithSecurity([String]$Path,[System.Security.AccessControl.DirectorySecurity]$Security) {
        # Determine if the path already exists; the .NET methods return an existing folder without applying the ACL, so the folder must be new
        If ([System.IO.Directory]::Exists($Path) -eq $true -Or [System.IO.File]::Exists($Path) -eq $true) {
            # Path exists; throw
            throw ("'" + $Path + "' already exists.")
        }
        # Determine if .NET Framework's CreateDirectory accepts an ACL (Windows PowerShell 5.1); .NET 6 and later moved that to FileSystemAclExtensions (PowerShell 7)
        If ($null -ne [System.IO.Directory].GetMethod("CreateDirectory",[Type[]]@([String],[System.Security.AccessControl.DirectorySecurity]))) {
            # .NET Framework; create the folder with its ACL
            $null = [System.IO.Directory]::CreateDirectory($Path,$Security)
        } Else {
            # .NET 6 or later; look the type up by name, because a class resolves type literals when the script is parsed and .NET Framework doesn't have this one, then create the folder with its ACL
            $Extensions = "System.IO.FileSystemAclExtensions" -as [Type]
            $null = $Extensions::Create((New-Object -TypeName System.IO.DirectoryInfo -ArgumentList $Path),$Security)
        }
    }
    # METHODS: GetTempDirectory method
    Hidden [String] GetTempDirectory() {
        # Determine if the temporary folder doesn't exist yet
        If ([String]::IsNullOrEmpty($this.TempDirectory) -eq $true) {
            # Create a new folder with a random name; nothing else in %TEMP% is ever changed or deleted
            [String] $Path = Join-Path -Path $Env:TEMP -ChildPath ("ozo-lab-" + [Guid]::NewGuid().Guid)
            $this.NewSecureDirectory($Path)
            $this.TempDirectory = $Path
        }
        # Return the temporary folder
        return $this.TempDirectory
    }
    # METHODS: RemoveTempDirectory method
    Hidden [Void] RemoveTempDirectory() {
        # Determine if this run created a temporary folder
        If ([String]::IsNullOrEmpty($this.TempDirectory) -eq $false -And (Test-Path -LiteralPath $this.TempDirectory) -eq $true) {
            # Temporary folder exists; try to remove it
            Try {
                Remove-Item -LiteralPath $this.TempDirectory -Recurse -Force -Confirm:$false -ErrorAction Stop
                # Success
            } Catch {
                # Failure; warn
                $this.ozoLogger.Write(("Unable to remove the temporary folder '" + $this.TempDirectory + "' (" + $_.Exception.Message + "); remove it manually."),"Warning")
            }
        }
    }
    # METHODS: SaveOperatorCopy method
    Hidden [Void] SaveOperatorCopy([String]$Source,[String]$Destination,[String]$What) {
        # Determine if the operator gave no path
        If ([String]::IsNullOrEmpty($Destination) -eq $true) {
            # No path; return, because there is nothing to save
            return
        }
        # Try to save the copy, preparing it in the admin-only temporary folder because another account may control the operator's path; a failure only warns, because the original has already been used (PaulBlart F1)
        Try {
            # Resolve the operator's path to a full one
            [String] $FullPath = $this.Cmdlet.GetUnresolvedProviderPathFromPSPath($Destination)
            # Set the folder that will hold the copy
            $Folder = [System.IO.Directory]::GetParent($FullPath)
            # Iterate over that folder and every folder above it
            While ($null -ne $Folder) {
                # Determine if the folder is a junction or symbolic link (a reparse point), without following it
                If (([System.IO.File]::GetAttributes($Folder.FullName) -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                    # Folder is a reparse point; throw
                    throw ("'" + $Folder.FullName + "' is a junction or symbolic link; give a path in an ordinary folder")
                }
                # Go up one folder
                $Folder = $Folder.Parent
            }
            # Determine if something is already at the path
            If ([System.IO.File]::Exists($FullPath) -eq $true -Or [System.IO.Directory]::Exists($FullPath) -eq $true) {
                # Path is taken; determine if it isn't an ordinary file
                If (([System.IO.File]::GetAttributes($FullPath) -band ([System.IO.FileAttributes]::ReparsePoint -bor [System.IO.FileAttributes]::Directory)) -ne 0) {
                    # Path isn't an ordinary file; throw
                    throw ("'" + $FullPath + "' is a folder, junction or symbolic link")
                }
                # Path is an ordinary file; delete its name, as earlier versions did, which never changes a file that a hard link leads to
                [System.IO.File]::Delete($FullPath)
            }
            # Copy the file into the temporary folder under a new name
            [String] $Staged = Join-Path -Path $this.GetTempDirectory() -ChildPath ("copy-" + [Guid]::NewGuid().Guid + ".partial")
            [System.IO.File]::Copy($Source,$Staged,$false)
            # Build an access list for the copy that inherits nothing
            $Security = New-Object -TypeName System.Security.AccessControl.FileSecurity
            $Security.SetAccessRuleProtection($true,$false)
            # Iterate over the operator, Administrators and SYSTEM; give each full control
            ForEach ($Sid in @(@($this.TargetSid,"S-1-5-32-544","S-1-5-18") | Where-Object { [String]::IsNullOrEmpty($_) -eq $false } | Select-Object -Unique)) {
                $Security.AddAccessRule((New-Object -TypeName System.Security.AccessControl.FileSystemAccessRule -ArgumentList (New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList $Sid),"FullControl","Allow"))
            }
            # Apply the access list before the copy leaves the temporary folder
            Set-Acl -LiteralPath $Staged -AclObject $Security -Confirm:$false -ErrorAction Stop
            # Move the copy into place with .NET, which fails rather than replace anything that appeared at the path meanwhile
            [System.IO.File]::Move($Staged,$FullPath)
            # Log the saved copy
            $this.ozoLogger.Write(("Saved a copy of the " + $What + " at '" + $Destination + "'."),"Information")
            # Success
        } Catch {
            # Failure; warn
            $this.ozoLogger.Write(("Unable to save a copy of the " + $What + " at '" + $Destination + "' (" + $_.Exception.Message + ")."),"Warning")
        }
    }
    # METHODS: InvokeDownload method
    Hidden [Void] InvokeDownload([String]$Uri,[String]$Path,[String]$Sha256) {
        # Download to a .partial file, so an interrupted download is never mistaken for a complete one
        [String] $Partial = $Path + ".partial"
        # Try to download, check the hash and rename the file
        Try {
            # Download to the .partial file, with a progress bar unless the session is non-interactive; the bar is never logged
            Save-OZOLabDownload -Uri $Uri -OutFile $this.Cmdlet.GetUnresolvedProviderPathFromPSPath($Partial) -Activity ("Downloading " + (Split-Path -Path $Path -Leaf)) -ShowProgress:($this.NonInteractive -eq $false) -ErrorAction Stop
            # Determine if a hash is expected
            If ([String]::IsNullOrEmpty($Sha256) -eq $false) {
                # Hash is expected; log and compute it
                [String] $Name = Split-Path -Path $Path -Leaf
                $this.ozoLogger.Write([OZOLabPrerequisites]::GetHashMessage(("downloaded " + $Name),(New-Object -TypeName System.IO.FileInfo -ArgumentList $this.Cmdlet.GetUnresolvedProviderPathFromPSPath($Partial)).Length),"Information")
                [String] $Actual = (Get-FileHash -LiteralPath $Partial -Algorithm SHA256 -ErrorAction Stop).Hash
                # Determine if the hash doesn't match
                If ($Actual -ne $Sha256) {
                    # Hash doesn't match; throw
                    throw ("the SHA-256 hash is " + $Actual + ", not " + $Sha256)
                }
                # Hash matches; log
                $this.ozoLogger.Write(("The SHA-256 hash of " + $Name + " matches."),"Information")
            }
            # Set the full paths; .NET resolves a relative path against the process's folder, not PowerShell's
            [String] $PartialFullPath = $this.Cmdlet.GetUnresolvedProviderPathFromPSPath($Partial)
            [String] $FullPath = $this.Cmdlet.GetUnresolvedProviderPathFromPSPath($Path)
            # Determine if a file already has the final name; replace it, as earlier versions did
            If ([System.IO.File]::Exists($FullPath) -eq $true) {
                # File exists; delete it
                [System.IO.File]::Delete($FullPath)
            }
            # Rename the .partial file to the final name with .NET, which fails if a folder has that name; Move-Item would move the file inside the folder instead
            [System.IO.File]::Move($PartialFullPath,$FullPath)
            # Success
        } Catch {
            # Failure; determine if the .partial file is left over
            If ((Test-Path -LiteralPath $Partial) -eq $true) {
                # Partial file is left over; remove it
                Remove-Item -LiteralPath $Partial -Force -Confirm:$false -ErrorAction SilentlyContinue
            }
            # Rethrow the error
            throw
        }
    }
}

# MAIN
# Determine if the script was run rather than dot-sourced; the tests dot-source it to load the class without changing anything
If ($MyInvocation.InvocationName -ne ".") {
    # Hide the cmdlets' own progress bars (Invoke-RestMethod, Expand-Archive), which slow Windows PowerShell 5.1; Copy-OZOLabStream shows its own, throttled, for the downloads
    $ProgressPreference = "SilentlyContinue"
    # Collect the settings
    $Settings = @{
        FeatureName        = $FeatureName
        InternalIP         = $InternalIP
        InternalSwitchName = $InternalSwitchName
        LocalGroup         = $LocalGroup
        PrefixLength       = $PrefixLength
        Subnet             = $Subnet
        OscdimgExePath     = $OscdimgExePath
        SimExePath         = $SimExePath
        WinAdkFileUri      = $WinAdkFileUri
        WinAdkPath         = $WinAdkPath
        LabPath            = $LabPath
        LabZipPath         = $LabZipPath
        LabReleaseUri      = $LabReleaseUri
        LabReleaseCommit   = $LabReleaseCommit
        EvaluationISOs     = $EvaluationISOs
        LinuxISOs          = $LinuxISOs
        CustomISOPaths     = $CustomISOPaths
        Member             = $Member
    }
    # Set the command to show for running again: the bare name if this script is found on the PATH, otherwise its full path
    [String] $CommandText = "& " + [OZOLabPrerequisites]::QuoteArgument($PSCommandPath)
    # Find this script on the PATH
    $OnPath = Get-Command -Name ([System.IO.Path]::GetFileNameWithoutExtension($PSCommandPath)) -CommandType ExternalScript -ErrorAction SilentlyContinue
    # Determine if the script found on the PATH is this one
    If ($null -ne $OnPath -And @($OnPath)[0].Source -eq $PSCommandPath) {
        # Script is on the PATH; use its bare name
        $CommandText = [System.IO.Path]::GetFileNameWithoutExtension($PSCommandPath)
    }
    # Build the command to run again
    [String] $Rerun = [OZOLabPrerequisites]::BuildRerunCommand($CommandText,$PSCmdlet.ParameterSetName,$PSBoundParameters)
    # Set whether PowerShell was started with -NonInteractive, which Get-OZOUserInteractive doesn't detect
    [Boolean] $NonInteractive = [OZOLabPrerequisites]::TestNonInteractive([System.Environment]::GetCommandLineArgs())
    # Create the runner, run the steps, write one result object per step and exit with 0, 3010 or 1
    $Runner = [OZOLabPrerequisites]::new($PSCmdlet.ParameterSetName,$Settings,[String[]]@($PSBoundParameters.Keys),$PSCmdlet,[Boolean]$WhatIfPreference,$NonInteractive,$Rerun)
    $Runner.Run()
    $Runner.Results
    exit $Runner.ExitCode
}
