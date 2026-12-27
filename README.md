# OZO Lab Implement Prerequisites

## Description
This script prepares a Windows Hyper-V host for the One Zero One (OZO) Lab, a set of disposable test VMs (virtual machines) on Hyper-V. There are two labs, and you can build either or both: an Active Directory lab (a Windows Server domain controller and a Windows 11 client) and a Linux lab (AlmaLinux and Debian). The [OZO Lab series](https://onezeroone.dev/ozo-lab-part-i-introduction/) explains the lab step by step; this script automates two of its steps. It's for anyone building the lab, whether you're learning Windows or Linux administration or testing against real servers.

Building the lab has two roles, which can be different people on different computers:

- **The customization operator** builds the custom installer ISOs once, and keeps them or hands them to installation operators in the same organisation.
- **The installation operator** takes those ISOs and builds the lab VMs from them: the Active Directory lab, the Linux lab or both. Any number of people can start here, without doing the customization themselves.

The script has one mode for each role. Choose `-Customization` or `-Installation`; you can't use both at once. Each mode's section below stands on its own, so start at the one for your role:

- If you're building the custom ISOs, start at [Customization mode](#customization-mode).
- If someone has given you the custom ISOs, start at [Installation mode](#installation-mode).

Every step checks first and changes only what's missing, so you can run the script again at any time.

This script replaces `ozo-ad-lab-implement-customization-prerequisites` and `ozo-ad-lab-implement-installation-prerequisites`. If you used either of them, see [Upgrading from the earlier scripts](#upgrading-from-the-earlier-scripts).

## Prerequisites
- A computer that can run Hyper-V: Windows 10 or 11 Pro, Enterprise or Education, with virtualization turned on in the firmware. Windows Server is also supported, but hasn't been tested yet; see [Windows Server hosts](#windows-server-hosts).
- Windows PowerShell 5.1 or PowerShell 7, run as Administrator, in a session that a person is signed in to (not a scheduled task or a service).
- Three PowerShell modules, which the script loads when it starts: [OZO](https://github.com/onezeroone-dev/OZO-PowerShell-Module), [OZOFiles](https://github.com/onezeroone-dev/OZOFiles-PowerShell-Module) and [OZOLogger](https://github.com/onezeroone-dev/OZOLogger-PowerShell-Module). It requires exact versions of the OZO, OZOFiles and OZOLogger modules. `Install-Script` installs them with the script, beside any other versions you have.
- For the customization mode only: an internet connection, and space on the system drive for the Windows Assessment and Deployment Kit (ADK) Deployment Tools, two Windows evaluation ISOs (disc images) and two Linux ISOs, which together are several gigabytes.

## Installing the script
This script is published to the [PowerShell Gallery](https://learn.microsoft.com/powershell/gallery/overview). In an Administrator PowerShell session, run:

```powershell
Install-Script -Name ozo-lab-implement-prerequisites
```

This command installs the script and the modules it requires. If the script later says that modules are missing, see [Troubleshooting](#troubleshooting).

For the full help, including every parameter, run `Get-Help ozo-lab-implement-prerequisites -Full`.

## Customization mode
This section is for the customization operator: the person who builds the custom ISOs.

### What it does
In this order, the customization mode:

1. enables Hyper-V (a restart is needed the first time; see [Restarts](#restarts));
2. adds an account to the Hyper-V Administrators group, so you can run the lab without elevating (see [Hyper-V Administrators membership](#hyper-v-administrators-membership));
3. downloads the Windows ADK installer, checks that it's the real ADK from Microsoft, and installs the ADK Deployment Tools silently;
4. downloads the OZO Lab release from GitHub, checks it, and extracts it to `C:\ozo-lab`;
5. downloads the Windows 11 Enterprise and Windows Server 2025 evaluation ISOs into `C:\ozo-lab\ISO`, and checks their SHA-256 hashes;
6. downloads the AlmaLinux 10.3 and Debian 13.8.0 ISOs for the Linux lab into the same folder, and checks their SHA-256 hashes;
7. creates the lab network (see [The lab network](#the-lab-network)).

The customization mode always prepares for both labs, so it downloads the Windows ISOs even if you want only the Linux lab. That leaves you ready to build the other lab later; you choose which ISOs to build in the next step.

The downloads come before the restart, so the restart is the last thing you wait for.

### Run it
```powershell
ozo-lab-implement-prerequisites -Customization
```

If the script asks you to restart, restart and run the command it shows you, until the summary says "All prerequisites are satisfied".

### Hand over the custom ISOs
Next, run [ozo-lab-customize-isos](https://github.com/onezeroone-dev/OZO-Lab-Customize-ISOs) to build the custom ISOs, as described in [OZO Lab Part II: Customize the Installer ISOs](https://onezeroone.dev/ozo-lab-part-ii-customize-the-installer-isos/). Add `-AD` or `-Linux` to build only one lab's ISOs. It saves them in your *Downloads* folder:

- `OZO-AD-Lab-Windows-Client.iso`
- `OZO-AD-Lab-Windows-Server.iso`
- `OZO-Linux-Lab-AlmaLinux.iso`
- `OZO-Linux-Lab-Debian.iso`

The ISOs you built are the hand-over. Give them to whoever installs the lab, or keep them if you'll install it yourself. The installation operator needs nothing else from you: not the ADK, not `C:\ozo-lab`, and not the original ISOs.

**Warn them that the ISOs erase the first disk of any computer they boot, without asking.** They're only for the lab VMs, never for a physical computer.

The Windows ISOs contain Microsoft's evaluation software, so Microsoft's licence terms for it apply. Hand them only to people building the lab for the same organisation as you; anyone else should download the evaluation ISOs and build their own. Don't publish them.

If you added your SSH key to the Linux ISOs with `ozo-lab-customize-isos -PublicKeyPath`, don't hand those ISOs out: your key would control every VM built from them.

## Installation mode
This section is for the installation operator: the person who builds the lab VMs from the custom ISOs. You don't need to have run the customization mode.

### Before you start: the custom ISOs
You need the custom ISOs for the lab you're building, from whoever did the customization:

- **The Active Directory lab:** `OZO-AD-Lab-Windows-Client.iso` and `OZO-AD-Lab-Windows-Server.iso`
- **The Linux lab:** `OZO-Linux-Lab-AlmaLinux.iso` and `OZO-Linux-Lab-Debian.iso`

Put them in the *Downloads* folder of the account signed in to the desktop, which may not be the elevated account running the script. This page calls it your *Downloads* folder. The script checks for all four and warns about any that are missing, but doesn't fail, because you may be building only one lab. If you keep them somewhere else, pass the paths of the ones you need with `-CustomISOPaths`; the script then checks only those, and fails if one is missing.

If the script can't tell which account is signed in to the desktop, or can't use its *Downloads* folder, it warns that the custom ISOs weren't checked, and continues. To have them checked, pass their paths with `-CustomISOPaths`.

### What it does
In this order, the installation mode:

1. enables Hyper-V (a restart is needed the first time; see [Restarts](#restarts));
2. adds an account to the Hyper-V Administrators group, so you can run the lab without elevating (see [Hyper-V Administrators membership](#hyper-v-administrators-membership));
3. checks for the custom ISOs, and warns about any that are missing;
4. creates the lab network (see [The lab network](#the-lab-network)).

### Run it
```powershell
ozo-lab-implement-prerequisites -Installation
```

If the script asks you to restart, restart and run the command it shows you, until the summary says "All prerequisites are satisfied". If it adds that custom ISOs are missing for a lab you're building, put them in your *Downloads* folder first. If it adds that it couldn't check for the custom ISOs, make sure you have them. Next, create the lab VMs, as described in [OZO Lab Part III: Create the Virtual Machines](https://onezeroone.dev/ozo-lab-part-iii-create-the-virtual-machines/): run `ozo-lab-create-vms -AD` for the Active Directory lab, `ozo-lab-create-vms -Linux` for the Linux lab, or `ozo-lab-create-vms` for both.

## Syntax
### Customization
```powershell
ozo-lab-implement-prerequisites
    -Customization
    [-FeatureName <String>]
    [-InternalIP <String>]
    [-InternalSwitchName <String>]
    [-LocalGroup <String>]
    [-Member <String>]
    [-PrefixLength <Int32>]
    [-Subnet <String>]
    [-OscdimgExePath <String>]
    [-SimExePath <String>]
    [-WinAdkFileUri <String>]
    [-WinAdkPath <String>]
    [-LabPath <String>]
    [-LabZipPath <String>]
    [-LabReleaseUri <String>]
    [-LabReleaseCommit <String>]
    [-EvaluationISOs <Hashtable>]
    [-LinuxISOs <Hashtable>]
    [-WhatIf]
    [-Confirm]
    [<CommonParameters>]
```

### Installation
```powershell
ozo-lab-implement-prerequisites
    -Installation
    [-FeatureName <String>]
    [-InternalIP <String>]
    [-InternalSwitchName <String>]
    [-LocalGroup <String>]
    [-Member <String>]
    [-PrefixLength <Int32>]
    [-Subnet <String>]
    [-CustomISOPaths <String[]>]
    [-WhatIf]
    [-Confirm]
    [<CommonParameters>]
```

Neither mode is the default: you must give `-Customization` or `-Installation`.

## Parameters
|Parameter|Mode|Description|Default|
|---------|----|-----------|-------|
|`Customization`|Customization|Prepares this host to build the custom ISOs.|None|
|`Installation`|Installation|Prepares this host to install and run the lab VMs.|None|
|`FeatureName`|Both|Specifies the Windows optional feature to enable. On Windows Server, the default is the `Hyper-V` role.|`Microsoft-Hyper-V-All`|
|`InternalIP`|Both|Specifies the host's address on the lab network.|`172.16.1.1`|
|`InternalSwitchName`|Both|Specifies the name of the internal Hyper-V switch for the lab network. The alias is `HyperVSwitch`. A name you give is used exactly, without the fallback to `OZO AD Lab NAT`.|`OZO Lab NAT`, or an existing `OZO AD Lab NAT`|
|`LocalGroup`|Both|Specifies the local group to add the account to, by security identifier (SID) or name.|`S-1-5-32-578` (Hyper-V Administrators, in any Windows language)|
|`Member`|Both|Specifies the account to add to the Hyper-V Administrators group, as `DOMAIN\user`, `COMPUTER\user`, `.\user` or a SID. The alias is `Account`. See [Choosing the account](#choosing-the-account).|The account running the script|
|`PrefixLength`|Both|Specifies the prefix length of the lab network.|`24`|
|`Subnet`|Both|Specifies the lab network's address.|`172.16.1.0`|
|`OscdimgExePath`|Customization|Specifies the path to `oscdimg.exe` from the Windows ADK Deployment Tools.|The standard ADK installation path|
|`SimExePath`|Customization|Specifies the path to `imgmgr.exe` (Windows System Image Manager) from the Windows ADK Deployment Tools.|The standard ADK installation path|
|`WinAdkFileUri`|Customization|Specifies the URI of the Windows ADK installer.|`https://go.microsoft.com/fwlink/?linkid=2289980`|
|`WinAdkPath`|Customization|Specifies where to save the Windows ADK installer. The path only receives a copy for you to keep; see [Downloads](#downloads).|No copy; the installer is used in a new temporary folder, removed when the script ends|
|`LabPath`|Customization|Specifies the folder for the OZO Lab release. The alias is `OZOADLabPath`.|`$Env:SystemDrive\ozo-lab`|
|`LabZipPath`|Customization|Specifies where to save the OZO Lab release archive while it is extracted. The path only receives a copy for you to keep; see [Downloads](#downloads). The alias is `OZOADLabZipPath`.|No copy; the archive is used in a new temporary folder, removed when the script ends|
|`LabReleaseUri`|Customization|Specifies the GitHub API URI of the OZO Lab release to download. The alias is `OZOADLabZipUri`.|The release this version of the script was tested with (`v2.1.1`)|
|`LabReleaseCommit`|Customization|Specifies the commit that the OZO Lab release archive must contain, as at least its first 7 hexadecimal digits. If you change `-LabReleaseUri`, give the matching commit too.|The commit of the tested release|
|`EvaluationISOs`|Customization|Specifies the evaluation ISOs to download into the ISO folder under `-LabPath`, as a hashtable of file names and sources. Each source is a URI, or a hashtable with the keys `Uri` and `Sha256`.|Windows 11 Enterprise and Windows Server 2025 evaluation, build 26100.1742, with their SHA-256 hashes|
|`LinuxISOs`|Customization|Specifies the Linux ISOs to download into the ISO folder under `-LabPath`, as a hashtable of file names and sources. Each source is a hashtable with the keys `Uri` (a URI, or a list of URIs to try in order) and `Sha256` (required).|AlmaLinux 10.3 as `almalinux.iso` and Debian 13.8.0 as `debian.iso`, with their SHA-256 hashes|
|`CustomISOPaths`|Installation|Specifies the custom ISOs to check for. With the default, the script only warns if ISOs are missing or it can't check for them; a path you give must exist.|All four custom ISOs in [your *Downloads* folder](#before-you-start-the-custom-isos): `OZO-AD-Lab-Windows-Client.iso`, `OZO-AD-Lab-Windows-Server.iso`, `OZO-Linux-Lab-AlmaLinux.iso` and `OZO-Linux-Lab-Debian.iso`|
|`WhatIf`|Both|Shows what the script would change without changing anything. The checks still run, and the script doesn't offer to restart.|Off|
|`Confirm`|Both|Prompts you for confirmation before each change.|Off|

## Examples
### Example 1: Prepare a host to build the custom ISOs
```powershell
ozo-lab-implement-prerequisites -Customization
```

This command prepares the host for the customization operator: Hyper-V, the ADK Deployment Tools, the OZO Lab release in `C:\ozo-lab`, the evaluation ISOs, the Linux ISOs and the lab network.

### Example 2: Prepare a host to install the lab
```powershell
ozo-lab-implement-prerequisites -Installation
```

This command prepares the host for the installation operator, with the custom ISOs in your *Downloads* folder.

### Example 3: Use custom ISOs from another folder
```powershell
ozo-lab-implement-prerequisites -Installation -CustomISOPaths "D:\ISO\OZO-AD-Lab-Windows-Client.iso","D:\ISO\OZO-AD-Lab-Windows-Server.iso"
```

This command prepares the host with the Active Directory lab's custom ISOs in `D:\ISO`. The script checks only those two.

### Example 4: Add a named account to Hyper-V Administrators
```powershell
ozo-lab-implement-prerequisites -Installation -Member 'CONTOSO\alice'
```

This command adds `CONTOSO\alice`, rather than the account running the script, to the Hyper-V Administrators group.

### Example 5: See what would change
```powershell
ozo-lab-implement-prerequisites -Customization -WhatIf
```

This command runs every check and shows what the customization mode would change, without changing anything.

### Example 6: Show the outcome of each step
```powershell
ozo-lab-implement-prerequisites -Installation | Format-Table -Property Step, Status, Message -Wrap
```

This command prepares the host and shows a table of each step's outcome.

## Restarts
Enabling Hyper-V needs a restart; so, now and then, does installing the ADK. When a restart is needed, the script:

1. finishes every step that can run before the restart, including the downloads;
2. skips the lab network, because Hyper-V isn't running until after the restart;
3. shows the exact command to run after the restart, with the same parameters you gave;
4. asks whether to restart now. Answer Y to restart, or N to restart later yourself.

The script never restarts without asking. With `-WhatIf`, it doesn't ask. After the restart, run the command it showed you; the steps that are already done report `Satisfied`, and the lab network is created. If you passed `-EvaluationISOs` or `-LinuxISOs`, the command shows `<the same hashtable as before>` in its place, because a hashtable can't be shown as text; put your hashtable back in before you run it.

The script ends with one of these exit codes, which you can read from `$LASTEXITCODE`:

|Exit code|Meaning|
|---------|-------|
|`0`|Every prerequisite is satisfied, or nothing was changed because of `-WhatIf` or a declined confirmation.|
|`3010`|A restart is needed. Restart, then run the command the script showed you.|
|`1`|At least one step failed, or an unexpected error stopped the run. After a failed step, the summary lists the failed steps, and each step's message says what to do. After an unexpected error, the script writes the results of any steps that ran, then the error.|

The script also warns, without stopping, when Windows reports a restart pending from other updates.

## Hyper-V Administrators membership
This script adds an account to the Hyper-V Administrators group so you can run the lab without elevating: the account you ran it as, or the one you name with `-Member`. If you elevate with a separate administrator account, this script asks whether to add your everyday account instead (answer N if you keep a separate administrator account on purpose). That membership is close to full administrator access to this computer: anything running as that account can use Hyper-V to take control of it. If you deliberately work as a standard user, consider whether the convenience is worth it, and when you've finished with the lab, remove the membership from an elevated PowerShell:

```powershell
Remove-LocalGroupMember -SID S-1-5-32-578 -Member '<account>'
```

The summary at the end of each run shows this command with the account filled in. The account must sign out and back in before the membership takes effect.

When the account being added isn't a member of the local Administrators group, or the script can't tell whether it is, the script warns you before adding it.

### Choosing the account
The script works out which account to add like this:

- **You give `-Member`:** that account is added, and the script doesn't ask.
- **Your desktop and the elevated session are the same account:** that account is added, and the script doesn't ask.
- **Your desktop is signed in as a different account** (for example, a standard user who elevated with separate administrator credentials): the script names both accounts and asks which to add. Only Windows' own File Explorer (`explorer.exe` in the Windows folder) identifies the desktop account. If File Explorer runs as more than one account in your session, the script can't tell which one is signed in: it stops before changing anything, names the accounts and exits with `1`. Close the other accounts' File Explorer windows, or sign out and back in, or name the account with `-Member`.
  - **Y** adds your desktop account, so it can use Hyper-V without elevating.
  - **N** adds the elevated administrator account, and your desktop account still elevates to use Hyper-V.
  - **With `-WhatIf`**, it doesn't ask; its message names the `-Member` command to use for the desktop account.
  - **In a session started with `-NonInteractive`**, or if the question can't be asked, it adds the elevated account and logs the `-Member` command for the desktop account.
- **On a later run,** if either account is already a member, the script doesn't ask again.

`-Member` accepts `DOMAIN\user`, `COMPUTER\user`, `.\user` or a SID. It's checked before any step changes anything, and the script refuses:

- well-known accounts and groups, such as Everyone and Authenticated Users (any SID that doesn't start with `S-1-5-21-` or `S-1-12-1-`);
- the Guest account, and the Domain Users, Domain Guests and Domain Computers groups;
- local groups.

The script can't tell a domain or Microsoft Entra ID group from a user, so don't give it a group. Microsoft Entra ID accounts (`AzureAD\user`, or a SID that starts with `S-1-12-1-`) are expected to work, but haven't been tested yet.

## The lab folder and downloads
The customization mode extracts the OZO Lab release to `C:\ozo-lab` (or `-LabPath`) and creates that folder so that only administrators can change it, with one exception for the *operator*: the account added to the Hyper-V Administrators group, who customizes the lab. The ISO customization reads its files from there and mounts Windows images in it, which is why it must be protected.

If `-LabPath` doesn't exist yet, the script also creates any missing folders above it, for administrators only, as before. A standard operator can't browse those folders in File Explorer, but can open the lab folder by typing its full path. Before it downloads anything, the script refuses a `-LabPath` with a junction, symbolic link or mounted folder anywhere above it, and names the link, because such a link could lead anywhere on the computer; choose a path on a drive letter with no links, such as `C:\ozo-lab`.

### Who can use the folder
|Folder|Operator|
|------|--------|
|`C:\ozo-lab` and everything in it, unless listed below|Read and list|
|`Builds\Windows Client`, `Builds\Windows Server`, `Builds\AlmaLinux`, `Builds\Debian`|Edit, create and delete the files and folders inside; can't delete or replace the four folders themselves|
|`ISO`, `WIM`|Read and list. Run Windows System Image Manager as Administrator, because it writes its catalog next to the Windows image (WIM) file.|
|`Mount`|No access (administrators only)|

Files the operator creates in `Builds` can't have their permissions changed, even by the operator (an OWNER RIGHTS entry limits the owner to Modify). `ozo-lab-customize-isos` never writes into `Builds`: it builds from an administrators-only copy.

### If the folder already exists
The script keeps an existing folder only if it's all of these:

- complete, apart from the missing folders described below;
- owned by Administrators or SYSTEM;
- closed to permissions inherited from the folder above it;
- free of any permissions beyond those in the table;
- an ordinary folder, with no junction or symbolic link anywhere inside it.

Otherwise the script stops and says why. These are the cases you might meet:

- **Only administrators can read the folder,** as earlier versions of this script created it. The script adds the operator's access.
- **The folder was set up for another account.** A folder has one operator, so the script stops and names both accounts. Run it again with `-Member` set to the first account, or remove that account's permissions.
- **An account has permissions the script doesn't give,** for example permission to delete `Builds\Windows Client` itself. The script stops and shows the command that removes them, such as `icacls "C:\ozo-lab" /remove:g *S-1-5-21-...-1001 /T /C`. The command removes all of that account's permissions, so if the account is the operator's, run the script again afterwards to give back the access in the table. If the account is a local administrator, who could change the folder anyway, the script only warns.
- **Only the empty `Mount` folder is missing.** Git doesn't keep empty folders, so a copy made from the OZO Lab repository lacks it. Once the other checks pass, the script creates it, for administrators only.
- **`Builds\AlmaLinux` or `Builds\Debian` is missing,** as in a lab folder from an earlier version. The script only warns. Any other missing item stops it.
- **The folder is a junction or symbolic link, or holds one,** including in `Builds`. The script stops, because such a link could lead anywhere on the computer, and the OZO Lab release never contains one. `Mount` itself is checked but not searched inside, because a Windows image left mounted there by an interrupted ISO customization holds junctions of its own.
- **The folder appears while the release is downloading.** The script stops rather than move the release inside it.

If you add files to the folder yourself, such as ISOs, copy them in rather than move them. A moved file can keep its old permissions, which may let other accounts change it, and the script may not notice.

An older `C:\ozo-ad-lab` folder from an earlier version of the lab isn't used or changed; the script reminds you to remove it when you no longer need it.

### Downloads
The script checks what it downloads before using it:

- **Downloads in progress** are saved under a `.partial` name, so an interrupted download is never mistaken for a complete one. Each download shows a progress bar, except in a PowerShell session started with `-NonInteractive`; the progress isn't logged.
- **Temporary files** go in a new folder under `%TEMP%` that only administrators can change from the moment it's created, and the script removes that folder when it ends. The ADK installer and the release archive are always downloaded, checked and used there.
- **Copies for you to keep:** if you pass `-WinAdkPath` or `-LabZipPath`, the script also saves a copy at that path, and never reads it. The copy is made in the temporary folder, given full control for the operator, Administrators and SYSTEM only, and then moved to your path. If the copy can't be saved, for example because the path is inside a junction or symbolic link, the script only warns.
- **The Windows ADK installer** is run only if its Authenticode signature is valid, it's signed by Microsoft Corporation and issued by a Microsoft Corporation certificate authority (both names read from the certificate itself), and its product name is "Windows Assessment and Deployment Kit". The script installs only the Deployment Tools, silently, and waits up to 30 minutes for it.
- **The ADK's licence terms:** because the installation is silent, you don't see the ADK's licence terms; by running the customization mode, you accept them. Microsoft shows the terms only in the ADK installer, not on the [Windows ADK download page](https://learn.microsoft.com/windows-hardware/get-started/adk-install): to read them first, download the installer from that page and run it yourself as far as its licence page. Once the ADK is installed, they're in `C:\Program Files (x86)\Windows Kits\10\Assessment and Deployment Kit\Docs\Eula`. The terms don't allow you to share, publish or distribute the ADK, so keep any copy of the installer that you save with `-WinAdkPath` for your own use.
- **The OZO Lab release** is pinned to the release that this version of the script was tested with, and to that release's commit, its exact version in Git (`-LabReleaseCommit`); an archive from any other commit is refused.
- **The evaluation ISOs** are Microsoft evaluation software, under Microsoft's licence terms; the [OZO Lab README](https://github.com/onezeroone-dev/OZO-Lab#license) says what those terms cover.
- **The Linux ISOs** come from AlmaLinux and Debian. Each has a second address, which the script tries if the first one fails, because the distributions move older versions to an archive.
- **All four ISOs** must match their pinned SHA-256 hashes. A download that doesn't match is deleted. An ISO already in the folder is checked on every run, which can take a minute or two for a Windows ISO; if it doesn't match, the step fails and the file is kept, so you can decide what to do with it. If another program has the ISO open, the step fails and asks you to close that program.
- **A folder with a downloaded file's name** stops the download step; the script never puts the file inside that folder.

## The lab network
Both modes create the same lab network: an internal Hyper-V switch named `OZO Lab NAT`, the host address `172.16.1.1/24` on that switch, and a network address translation (NAT) for `172.16.1.0/24`, so the lab VMs can reach the internet through the host.

- A host that already has the `OZO AD Lab NAT` switch from an earlier version of the lab keeps using it.
- If both `OZO Lab NAT` and `OZO AD Lab NAT` exist, the script stops and asks you to choose one with `-InternalSwitchName`.
- An existing NAT for the same address range is reused, whatever its name. Windows may allow only one NAT on a host; if creating it fails, the message lists the other NATs.

Lab VMs can reach your local network through NAT, with the host's IP address, so treat them as untrusted, and don't rely on the host's address to protect anything on your LAN. Never connect the lab switch to your local network, and don't expose the lab with port forwarding.

## Windows Server hosts
Windows Server hosts are supported, but haven't been tested yet. On Windows Server, the script installs the `Hyper-V` role and its management tools with `Install-WindowsFeature`, instead of enabling the client feature. If you run it on Windows Server, please [open an issue](https://github.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites/issues) to say how it went. To report a security problem, use [SECURITY.md](SECURITY.md) instead, not a public issue.

## Running without prompts
In a PowerShell session started with `-NonInteractive`, the script asks nothing. It adds the account running it to the Hyper-V Administrators group (see [Choosing the account](#choosing-the-account)), and when a restart is needed it shows the command to run again but doesn't offer to restart. `-Confirm` still asks before each change, so don't combine the two.

## Outputs
The script writes one `OZOLabPrerequisiteResult` object (a `PSCustomObject`) to the pipeline for each step, followed by one for the `Summary` step.

|Property|Description|
|--------|-----------|
|`Step`|The step: `Environment`, `Feature`, `LocalGroup`, `ADK`, `LabResources`, `EvaluationISOs`, `LinuxISOs`, `CustomISOs`, `Network`, `Unexpected` or `Summary`. `Unexpected` appears only if an unexpected error stopped the run; it's always `Failed`, and its message asks you to run the script again and report the error if it repeats.|
|`Status`|The outcome; see the next table.|
|`Message`|What happened, and what to do if anything is left.|

|Status|Meaning|
|------|-------|
|`Satisfied`|Nothing to do; the prerequisite was already in place. The `CustomISOs` step also reports this when it only warns that ISOs are missing or weren't checked; its message says which lab the missing ISOs are for, or that the ISOs weren't checked.|
|`Changed`|The script made the change.|
|`RestartRequired`|The change needs a restart to finish.|
|`Declined`|Nothing was changed, because of `-WhatIf` or a declined confirmation.|
|`Skipped`|An earlier step must finish first, such as the restart before the lab network.|
|`Failed`|The step failed; its message says why and what to do.|

The script also writes its progress, warnings and errors through OZOLogger.

## Troubleshooting
**The script says that modules are missing.** The script starts only with the exact module versions it requires. Windows PowerShell 5.1 says only that a module such as OZO is missing, even when a newer version is installed; PowerShell 7 also names the version. Run `Install-Script -Name ozo-lab-implement-prerequisites -Force` in the same PowerShell you run the script in (Windows PowerShell 5.1 or PowerShell 7). Running `Install-Script` again without `-Force` doesn't install missing modules. If you use PSResourceGet (the `Install-PSResource` command) instead of `Install-Script`, run `Install-PSResource -Name ozo-lab-implement-prerequisites -Reinstall`, which installs the required modules.

## Upgrading from the earlier scripts
This script replaces two scripts that stay on the PowerShell Gallery unchanged and are no longer maintained:

|Earlier script|Use instead|
|--------------|-----------|
|`ozo-ad-lab-implement-customization-prerequisites`|`ozo-lab-implement-prerequisites -Customization`|
|`ozo-ad-lab-implement-installation-prerequisites`|`ozo-lab-implement-prerequisites -Installation`|

Most parameters keep their names. These changed:

|Earlier parameter|Now|
|-----------------|---|
|`OZOADLabPath`|`LabPath` (the old name still works as an alias). The default folder is now `C:\ozo-lab`.|
|`OZOADLabZipPath`|`LabZipPath` (the old name still works as an alias). The archive is now used in the temporary folder, and a copy is saved at your path and stays there; earlier versions removed the archive after extracting it.|
|`OZOADLabZipUri`|`LabReleaseUri` (the old name still works as an alias). It now names a pinned release, not the latest one.|
|`OZOADLabISOs` (customization)|`EvaluationISOs`.|
|`OZOADLabISOs` (installation)|`CustomISOPaths`.|
|`OZOADLabDirLike`|Removed; the release is now checked by its commit.|

The default switch name is now `OZO Lab NAT`, but an existing `OZO AD Lab NAT` switch is found and used, so an existing host keeps working without changes.

## Running the tests
The unit tests are in the `Tests\Unit` folder and use [Pester](https://pester.dev) 5.5 or later. They replace Hyper-V, the network commands, the downloads and OZOLogger with test doubles, and never change the computer. They need [Git](https://git-scm.com), and the [OZO-PowerShell-Module](https://github.com/onezeroone-dev/OZO-PowerShell-Module), [OZOFiles-PowerShell-Module](https://github.com/onezeroone-dev/OZOFiles-PowerShell-Module) and [OZOLogger-PowerShell-Module](https://github.com/onezeroone-dev/OZOLogger-PowerShell-Module) repositories cloned beside this one. The tests take the modules from the tags for the versions the script requires in those repositories, never from installed copies; each repository can be on any branch, and the tests change nothing in it. If Git, a repository or a tag is missing, the run fails; for a missing tag, run `git fetch --tags` in that repository. Some tests run a copy of the script in a new Windows PowerShell 5.1 and PowerShell 7 process, to check its module requirements and exit codes. They must not be run in an elevated session, and the test script refuses to run in one. From the repository root, in a session that isn't elevated, run them in both PowerShell 7 and Windows PowerShell 5.1:

```powershell
pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1
```

Then run them again in both, started with `-NonInteractive`. These runs prove the script behaves when no one can answer a prompt: in a non-interactive session, a prompt that got past the test doubles fails the run instead of waiting for an answer.

```powershell
pwsh -NoProfile -NonInteractive -File .\Tests\Invoke-UnitTests.ps1
powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1
```

The test script exits with `0` only when the whole run passed. Otherwise it exits with `1`, so a test file that fails to load also fails the run, and it writes the numbers of failed tests, test files and setup blocks. It writes a warning for each skipped test, then the number of skipped tests; skipped tests don't change the exit code. The tests that check that the script refuses to start without an exact module version are skipped for a module whose exact version is installed where the new process finds it; in Windows PowerShell 5.1, that means installed for all users. In an elevated session, the test script refuses to run and exits with `1`. Add `-Output Detailed` to list every test. To run one test file or folder instead of all the unit tests, add `-Path`, for example `-Path .\Tests\Unit\Requires.Tests.ps1`. To install Pester, run `Install-Module -Name Pester -Scope CurrentUser -Force -SkipPublisherCheck`; `-Force` installs it beside the Pester 3.4.0 that ships with Windows.

To check the code with [PSScriptAnalyzer](https://learn.microsoft.com/powershell/utility-modules/psscriptanalyzer/overview), run:

```powershell
Invoke-ScriptAnalyzer -Path . -Recurse -Settings .\PSScriptAnalyzerSettings.psd1
```

### Live tests
The live tests in `Tests\Live` check what the test doubles can't, on a real disk:

- the administrators-only permissions and owner of a new folder;
- the operator's access to a lab folder;
- that an existing lab folder is trusted when it should be, including one with a junction directly under `Mount`, which is checked but not searched;
- that a lab folder is refused when the running account owns it, other accounts can change it, it holds a junction, or it is one;
- the ADK installer check, against real Microsoft downloads.

They need an elevated session with the exact versions of the OZO, OZOFiles and OZOLogger modules that the script requires installed, and you opt in by setting `OZO_LIVE_TESTS` to `1`. The tests create two folders under `$Env:TEMP`, one of them holding junctions that point only inside it, and remove both afterwards. They never run an installer, enable a feature or change the network.

To run the folder tests only:

```powershell
$Env:OZO_LIVE_TESTS = "1"
Invoke-Pester -Path .\Tests\Live -Tag Live -Output Detailed
```

The two ADK tests also need a real Windows ADK installer (from `https://go.microsoft.com/fwlink/?linkid=2289980`) and a real Windows Driver Kit installer (from `https://go.microsoft.com/fwlink/?linkid=2128854`), which the check must refuse; without them, those tests are skipped. To run every live test:

```powershell
$Env:OZO_LIVE_TESTS = "1"
$Container = New-PesterContainer -Path .\Tests\Live -Data @{ AdkInstaller = "C:\Temp\adksetup.exe"; WdkInstaller = "C:\Temp\wdksetup.exe" }
Invoke-Pester -Container $Container -Tag Live -Output Detailed
```

## Changelog
See [the OZO Lab Implement Prerequisites change log](CHANGELOG.md).

## License
Copyright (C) 2025-2026 Andy Lievertz.

This script is free software, released under the [GNU General Public License, version 3 only (GPL-3.0-only)](LICENSE). It comes with no warranty, to the extent permitted by law; see sections 15 and 16 of the licence. Version 1.0.4 is the first release under version 3; versions 1.0.3 and earlier were released under version 2 of the licence, and keep the licence they shipped with.

## Trademarks
AlmaLinux is a trademark of the AlmaLinux OS Foundation. Debian is a registered trademark owned by Software in the Public Interest, Inc. Linux is the registered trademark of Linus Torvalds in the U.S. and other countries. Active Directory, Hyper-V, Microsoft Entra ID, PowerShell, Windows and Windows Server are trademarks of the Microsoft group of companies. GitHub is a trademark of GitHub, Inc. Claude and Claude Code are trademarks of Anthropic. This project isn't affiliated with, sponsored by or endorsed by any of these organisations; their names are used only to identify the software that the script works with or was built with.

## Acknowledgements
Special thanks to my employer, [Sonic Healthcare USA](https://sonichealthcareusa.com), who supports the growth of my PowerShell skillset and enables me to contribute portions of my work product to the PowerShell community.

The maintainer wrote the earlier `ozo-ad-lab-implement-installation-prerequisites` and `ozo-ad-lab-implement-customization-prerequisites` scripts, which this script replaces. Version 1.0.0 of `ozo-lab-implement-prerequisites` and later were developed with Claude (Anthropic) through Claude Code. The maintainer directed and reviewed that work and remains responsible for the whole script.
