BeforeAll {
    # Load the test doubles, which extract the exact OZO, OZOLogger and OZOFiles versions from their Git tags, import them and refuse an elevated session
    . (Join-Path -Path $PSScriptRoot -ChildPath "..\Support\OZOTestDoubles.ps1")
    $script:ScriptPath = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath "..\..\ozo-lab-implement-prerequisites.ps1")).ProviderPath
    $script:Lines = [System.IO.File]::ReadAllLines($script:ScriptPath)
    # The exact versions the script requires, extracted from the module repositories' tags (OZOTestModules.ps1): each one's version, the folder to put in PSModulePath and the module base a child must report
    $script:Pin = $script:OZOPinnedModule
    $script:PinBase = @{}
    ForEach ($ModuleName in $script:Pin.Keys) { $script:PinBase[$ModuleName] = Split-Path -Path $script:Pin[$ModuleName].Manifest -Parent }
    $script:Root = Join-Path -Path $TestDrive -ChildPath "Child"
    $null = New-Item -ItemType Directory -Path $script:Root -Force

    # Write a fake module under Root\<Folder>\<Name>\<Version>; the fake OZOLogger's New-OZOLogger prints each message, and nothing runs while a fake loads (powershell-pitfalls.md: exit code 0 under #Requires)
    Function New-FakeModule {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper; it writes files under the Pester TestDrive only.')]
        [CmdletBinding()]
        Param ([String]$Folder, [String]$Name, [String]$Version, [String]$Guid, [String]$Body)
        $Base = Join-Path -Path $script:Root -ChildPath ($Folder + "\" + $Name + "\" + $Version)
        $null = New-Item -ItemType Directory -Path $Base -Force
        [System.IO.File]::WriteAllText((Join-Path -Path $Base -ChildPath ($Name + ".psm1")), $Body, [System.Text.Encoding]::ASCII)
        [System.IO.File]::WriteAllText((Join-Path -Path $Base -ChildPath ($Name + ".psd1")), ("@{ RootModule = '" + $Name + ".psm1'; ModuleVersion = '" + $Version + "'; GUID = '" + $Guid + "'; FunctionsToExport = '*' }"), [System.Text.Encoding]::ASCII)
        return (Join-Path -Path $script:Root -ChildPath $Folder)
    }
    $PrintingLogger = 'Function New-OZOLogger { $Logger = [PSCustomObject]@{}; $Logger | Add-Member -MemberType ScriptMethod -Name Write -Value { Param ([String]$Message, [String]$Level) [Console]::WriteLine("LOG " + $Level + ": " + $Message) }; $Logger }'
    $script:LoggerFolder = New-FakeModule -Folder "Logger" -Name "OZOLogger" -Version "1.2.2" -Guid "bfac40de-f4c1-4607-b0e6-ebd1ce8ca9a3" -Body $PrintingLogger
    # A fake OZOLogger whose Write throws a .NET exception for the start message, before Run()'s own Try, and prints every other message; 1.0.2 exited 0 when that exception escaped (1.0.3)
    $script:BadLoggerFolder = New-FakeModule -Folder "BadLogger" -Name "OZOLogger" -Version "1.2.2" -Guid "bfac40de-f4c1-4607-b0e6-ebd1ce8ca9a3" -Body 'Function New-OZOLogger { $Logger = [PSCustomObject]@{}; $Logger | Add-Member -MemberType ScriptMethod -Name Write -Value { Param ([String]$Message, [String]$Level) If ($Message -like "Process starting*") { throw [System.InvalidOperationException]::new("injected logger failure") }; [Console]::WriteLine("LOG " + $Level + ": " + $Message) }; $Logger }'
    # Fakes of other versions, each in its own folder, keyed "<Name> <Version>": the next version above each exact one, and the version below it that was 1.0.4's minimum (OZO 1.10.0, OZOFiles 1.3.0, OZOLogger 1.2.1); 1.0.4 accepted all six, and the fake loggers work, so a script that accepted one would run to its end and the refusal tests would fail
    $script:OtherFolder = @{}
    ForEach ($Other in @(
        @{ Name = "OZO"; Version = "1.11.1"; Guid = "c3ef00b7-bd75-482f-bbe1-9291799943b9"; Body = 'Function Get-OZOFakeOther { "other" }' }
        @{ Name = "OZO"; Version = "1.10.0"; Guid = "c3ef00b7-bd75-482f-bbe1-9291799943b9"; Body = 'Function Get-OZOFakeOther { "other" }' }
        @{ Name = "OZOFiles"; Version = "1.4.1"; Guid = "dbf0be63-db6e-44cd-bed5-57460b52b64f"; Body = 'Function Get-OZOFakeOther { "other" }' }
        @{ Name = "OZOFiles"; Version = "1.3.0"; Guid = "dbf0be63-db6e-44cd-bed5-57460b52b64f"; Body = 'Function Get-OZOFakeOther { "other" }' }
        @{ Name = "OZOLogger"; Version = "1.2.3"; Guid = "bfac40de-f4c1-4607-b0e6-ebd1ce8ca9a3"; Body = $PrintingLogger }
        @{ Name = "OZOLogger"; Version = "1.2.1"; Guid = "bfac40de-f4c1-4607-b0e6-ebd1ce8ca9a3"; Body = $PrintingLogger }
    )) {
        $script:OtherFolder[($Other.Name + " " + $Other.Version)] = New-FakeModule -Folder ("Other-" + $Other.Name + "-" + $Other.Version) -Name $Other.Name -Version $Other.Version -Guid $Other.Guid -Body $Other.Body
    }
    $script:SystemModules = Join-Path -Path ([Environment]::SystemDirectory) -ChildPath "WindowsPowerShell\v1.0\Modules"

    # Write the child copy: the script without its elevation line, so it runs unelevated, with stubs, defined after Set-StrictMode, for every command that reads or changes the host; each stub that should run prints a marker, and every other one throws
    $script:Lines[2] | Should -BeExactly "#Requires -RunAsAdministrator"
    $script:Lines[1] | Should -Match '^#Requires -Modules '
    $UserSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $Stub = [System.Collections.Generic.List[String]]::new()
    $Stub.Add('# --- TEST STUBS: every command that reads or changes the host is replaced below ---')
    ForEach ($Name in @("Enable-WindowsOptionalFeature", "Get-WindowsFeature", "Install-WindowsFeature", "Add-LocalGroupMember", "New-VMSwitch", "New-NetIPAddress", "New-NetNat", "Restart-Computer", "Start-Process", "Invoke-RestMethod", "Invoke-WebRequest", "Save-OZODownload", "Expand-Archive", "Set-Acl", "Invoke-CimMethod", "Get-OZOYesNo")) {
        $Stub.Add('Function global:' + $Name + ' { [CmdletBinding()] Param ([Parameter(ValueFromRemainingArguments = $true)] $Rest) throw "STUB: unexpected ' + $Name + '" }')
    }
    # Get-CimInstance answers the edition and hypervisor reads; Get-OZODesktopUserSid's Win32_Process read throws here, so it returns no desktop account, as it does when it can't tell
    $Stub.Add('Function global:Get-CimInstance { [CmdletBinding()] Param ([String]$ClassName, [String]$Filter) Switch ($ClassName) { "Win32_OperatingSystem" { [PSCustomObject]@{ ProductType = 1 } } "Win32_ComputerSystem" { [PSCustomObject]@{ HypervisorPresent = $true } } default { throw ("STUB: unexpected Get-CimInstance " + $ClassName) } } }')
    $Stub.Add('Function global:Get-WindowsOptionalFeature { [CmdletBinding()] Param ([Switch]$Online, [String]$FeatureName) [Console]::WriteLine("STUB CALLED Get-WindowsOptionalFeature"); [PSCustomObject]@{ FeatureName = $FeatureName; State = $env:OZO_PRE_FEATURE } }')
    $Stub.Add('Function global:Get-LocalGroup { [CmdletBinding()] Param ($SID, $Name) [PSCustomObject]@{ Name = "Hyper-V Administrators"; SID = "S-1-5-32-578" } }')
    $Stub.Add('Function global:Get-LocalGroupMember { [CmdletBinding()] Param ($Group, $SID) [PSCustomObject]@{ Name = "Member"; SID = "' + $UserSid + '"; ObjectClass = "User" } }')
    $Stub.Add('Function global:Get-Service { [CmdletBinding()] Param ($Name) [PSCustomObject]@{ Name = "vmms"; Status = "Running" } }')
    $Stub.Add('Function global:Get-VMSwitch { [CmdletBinding()] Param () [Console]::WriteLine("STUB CALLED Get-VMSwitch"); [PSCustomObject]@{ Name = "OZO Lab NAT"; SwitchType = "Internal" } }')
    $Stub.Add('Function global:Get-NetAdapter { [CmdletBinding()] Param () [PSCustomObject]@{ Name = "vEthernet (OZO Lab NAT)"; ifIndex = 21 } }')
    $Stub.Add('Function global:Get-NetIPAddress { [CmdletBinding()] Param ($AddressFamily) [PSCustomObject]@{ IPAddress = "172.16.1.1"; InterfaceIndex = 21; PrefixLength = 24 } }')
    $Stub.Add('Function global:Get-NetNat { [CmdletBinding()] Param () [PSCustomObject]@{ Name = "OZO Lab NAT"; InternalIPInterfaceAddressPrefix = "172.16.1.0/24" } }')
    $Stub.Add('Function global:Get-OZOPendingReboot { [CmdletBinding()] Param () [PSCustomObject]@{ RestartPending = $false; Signals = [String[]]@(); PendingFileRename = $false } }')
    # The child runs with -NonInteractive, so a prompt fails instead of waiting; Get-OZOUserInteractive is stubbed True, because since OZO 1.9.0 it returns False there and the script would stop at its environment check (reported, not changed here)
    $Stub.Add('Function global:Get-OZOUserInteractive { $true }')
    $Stub.Add('ForEach ($StubModule in @(Get-Module -Name OZO, OZOFiles, OZOLogger)) { [Console]::WriteLine("STUB MODULE " + $StubModule.Name + " " + $StubModule.Version + " " + $StubModule.ModuleBase) }')
    $Stub.Add('# --- END TEST STUBS ---')
    $Copy = [System.Collections.Generic.List[String]]::new()
    For ($Index = 0; $Index -lt $script:Lines.Count; $Index++) {
        If ($Index -eq 2) { continue }
        $Copy.Add($script:Lines[$Index])
        If ($script:Lines[$Index] -ceq "Set-StrictMode -Version Latest") { $Copy.AddRange($Stub) }
    }
    $Copy | Should -Contain "# --- END TEST STUBS ---"
    $script:Child = Join-Path -Path $script:Root -ChildPath "ozo-lab-implement-prerequisites.ps1"
    [System.IO.File]::WriteAllText($script:Child, (($Copy -join "`r`n") + "`r`n"), [System.Text.Encoding]::ASCII)

    # Write a second, small script for the exit-code check with the three real modules: the script's own first two lines, so the same #Requires, then the loaded modules and an exit with the code given. It never calls a module function, so the real OZOLogger writes no event
    $script:ExitCodeScript = Join-Path -Path $script:Root -ChildPath "OZO.Test.ExitCode.ps1"
    [System.IO.File]::WriteAllText($script:ExitCodeScript, ((@($script:Lines[0], $script:Lines[1], 'Param ([Int32]$Code)', 'ForEach ($Module in @(Get-Module -Name OZO, OZOFiles, OZOLogger)) { [Console]::WriteLine("REAL MODULE " + $Module.Name + " " + $Module.Version + " " + $Module.ModuleBase) }', 'exit $Code') -join "`r`n") + "`r`n"), [System.Text.Encoding]::ASCII)

    # The custom ISOs, on the TestDrive; giving their paths keeps the child away from any Downloads folder
    $script:Arguments = @("-Installation", "-CustomISOPaths")
    $ISOs = @(ForEach ($Name in @("Client", "Server")) {
        $ISO = Join-Path -Path $script:Root -ChildPath ($Name + ".iso")
        [System.IO.File]::WriteAllText($ISO, "iso")
        $ISO
    })
    # -File passes one string, not an array (powershell-pitfalls.md), so give one ISO path
    $script:Arguments += $ISOs[0]

    # The hosts to run the child in: Windows PowerShell 5.1 always, and PowerShell 7 when it is installed
    $script:PowerShell51 = Join-Path -Path ([Environment]::SystemDirectory) -ChildPath "WindowsPowerShell\v1.0\powershell.exe"
    $script:PowerShell7 = @(Get-Command -Name pwsh.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1 | ForEach-Object { $_.Source })

    # Run a PowerShell child with the given module folders and Hyper-V feature state; return its output lines and exit code. It runs the stubbed copy of the script, or the given file with the given arguments, or the given command
    Function Invoke-Child {
        Param ([String]$Exe, [String[]]$ModuleFolders, [String]$Feature = "Enabled", [String[]]$Command = @(), [String]$File = $script:Child, [String[]]$FileArguments = $script:Arguments)
        $Variables = @{ PSModulePath = (($ModuleFolders + @($script:SystemModules)) -join ";"); OZO_PRE_FEATURE = $Feature }
        $Saved = @{}
        ForEach ($Key in $Variables.Keys) { $Saved[$Key] = [Environment]::GetEnvironmentVariable($Key, "Process") }
        $global:LASTEXITCODE = -999
        Try {
            ForEach ($Key in $Variables.Keys) { [Environment]::SetEnvironmentVariable($Key, $Variables[$Key], "Process") }
            # Standard error is merged so a failure shows in the output; a 5.1 child's stderr can become an ErrorRecord, so keep the preference at Continue
            $ErrorActionPreference = "Continue"
            If ($Command.Count -gt 0) {
                $Lines = @(& $Exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command $Command 2>&1 | ForEach-Object { [String]$_ })
            } Else {
                $Lines = @(& $Exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $File @FileArguments 2>&1 | ForEach-Object { [String]$_ })
            }
            $Code = $LASTEXITCODE
        } Finally {
            ForEach ($Key in $Saved.Keys) { [Environment]::SetEnvironmentVariable($Key, $Saved[$Key], "Process") }
        }
        return [PSCustomObject]@{ Out = ($Lines -join "`n"); Lines = $Lines; Code = $Code }
    }
    # Ask a child, started with the given module folders, which folders it really searches and which copies of the three modules it finds there (powershell-pitfalls.md: ask the child for its PSModulePath); Windows PowerShell 5.1 adds its Program Files folder after the given ones, and PowerShell 7 puts its user and Program Files folders before them
    Function Get-ChildModuleView {
        Param ([String]$Exe, [String[]]$ModuleFolders)
        # Each answer follows a marker, so a warning or other output can't pass for one, and a failure stops the probe with a nonzero exit code
        $Probe = Invoke-Child -Exe $Exe -ModuleFolders $ModuleFolders -Command @('$ErrorActionPreference = ''Stop''; ''CHILD-PATH '' + $env:PSModulePath; Get-Module -ListAvailable -Name OZO, OZOFiles, OZOLogger | ForEach-Object { ''CHILD-COPY '' + $_.Name + ''|'' + $_.Version + ''|'' + $_.ModuleBase }')
        $PathLine = @($Probe.Lines | Where-Object { $_ -clike "CHILD-PATH *" })
        # Determine if the probe failed; a failed probe must fail the test, never skip it
        If ($Probe.Code -ne 0 -or $PathLine.Count -ne 1) {
            # Probe failed; throw with its output
            throw ("The module probe in the child exited with " + $Probe.Code + ": " + $Probe.Out)
        }
        $Copies = @($Probe.Lines | Where-Object { $_ -clike "CHILD-COPY *" } | ForEach-Object {
            $Part = $_.Substring(11).Split("|")
            [PSCustomObject]@{ Name = $Part[0]; Version = [Version]$Part[1]; ModuleBase = $Part[2].Trim() }
        })
        return [PSCustomObject]@{ Folders = @($PathLine[0].Substring(11).Split(";") | ForEach-Object { $_.Trim().TrimEnd("\") } | Where-Object { $_ -ne "" }); Copies = $Copies }
    }
    # Return whether the path is inside one of the tests' own folders: the TestDrive folder of fakes, or the folder the tags were extracted to
    Function Test-OwnFolder {
        Param ([String]$Path)
        ForEach ($Own in @($script:Root, $script:OZOPinnedModuleRoot)) {
            If (($Path.TrimEnd("\") + "\").StartsWith(($Own.TrimEnd("\") + "\"), [System.StringComparison]::OrdinalIgnoreCase) -eq $true) { return $true }
        }
        return $false
    }
    # Return the module bases of the copies of exactly this version that the child finds outside the tests' own folders; such a copy satisfies the script's #Requires, so a test that expects a refusal can't run
    Function Get-ExactCopyElsewhere {
        Param ($View, [String]$Name, [Version]$Version)
        return @($View.Copies | Where-Object { $_.Name -eq $Name -and $_.Version -eq $Version -and (Test-OwnFolder -Path $_.ModuleBase) -eq $false } | ForEach-Object { $_.ModuleBase })
    }
    # Return the module bases of the exact copies, outside the tests' own folders, in a folder the child searches before the first of the tests' folders; the child would load such a copy instead of the tests' one, so a test that checks where the modules came from can't run
    Function Get-ExactCopyAhead {
        Param ($View)
        $First = -1
        For ($Index = 0; $Index -lt $View.Folders.Count; $Index++) {
            If ((Test-OwnFolder -Path $View.Folders[$Index]) -eq $true) { $First = $Index; break }
        }
        # Determine if the child doesn't search the tests' folders at all; that must fail the test, never skip it
        If ($First -lt 0) {
            throw ("The child doesn't search the tests' module folders: " + ($View.Folders -join "; "))
        }
        $Ahead = @(ForEach ($ModuleName in $script:Pin.Keys) {
            ForEach ($Base in @(Get-ExactCopyElsewhere -View $View -Name $ModuleName -Version $script:Pin[$ModuleName].Version)) {
                For ($Index = 0; $Index -lt $First; $Index++) {
                    If (($Base + "\").StartsWith(($View.Folders[$Index] + "\"), [System.StringComparison]::OrdinalIgnoreCase) -eq $true) { $Base; break }
                }
            }
        })
        return $Ahead
    }
}

AfterAll {
    Remove-OZOTestState
}

Describe "Exact module versions and exit codes under #Requires, in a -File child (1.0.1, 1.0.3 and 1.0.5)" -ForEach @(
    @{ HostName = "Windows PowerShell 5.1"; Key = "51" }
    @{ HostName = "PowerShell 7"; Key = "7" }
) {
    BeforeAll {
        $script:Exe = $(If ($Key -eq "51") { $script:PowerShell51 } Else { [String]($script:PowerShell7 | Select-Object -First 1) })
        # The exact OZO and OZOFiles from their tags, and a fake OZOLogger of the exact version that prints each message; in the script's #Requires order
        $script:GoodFolders = @($script:Pin["OZO"].ModuleFolder, $script:LoggerFolder, $script:Pin["OZOFiles"].ModuleFolder)
        # The next version above each exact one, to put ahead of the exact ones
        $script:NewerFolders = @($script:OtherFolder["OZO 1.11.1"], $script:OtherFolder["OZOLogger 1.2.3"], $script:OtherFolder["OZOFiles 1.4.1"])
        # What this host's child finds outside the tests' folders, asked once
        $script:View = $null
        $script:Ahead = @()
        If ([String]::IsNullOrEmpty($script:Exe) -eq $false) {
            $script:View = Get-ChildModuleView -Exe $script:Exe -ModuleFolders $script:GoodFolders
            $script:Ahead = @(Get-ExactCopyAhead -View $script:View)
        }
    }
    BeforeEach {
        If ([String]::IsNullOrEmpty($script:Exe) -eq $true) { Set-ItResult -Skipped -Because "PowerShell 7 isn't installed" }
    }
    Context "with the exact versions present" {
        BeforeEach {
            # These tests check that the child loaded the tests' own copies; they can't when this host has an exact copy in a folder the child searches first
            If ($script:Ahead.Count -gt 0) { Set-ItResult -Skipped -Because ("an exact copy is installed in a folder the child searches before the tests' folders, so it would be loaded instead: " + ($script:Ahead -join "; ")) }
        }
        It "RQ1 <HostName>: loads exactly OZO 1.11.0, OZOLogger 1.2.2 and OZOFiles 1.4.0 through #Requires, from the tests' folders and no other copy, and exits 0 when every prerequisite is satisfied" {
            # The copies from the tags are the versions written here
            [String]$script:Pin["OZO"].Version | Should -BeExactly "1.11.0"
            [String]$script:Pin["OZOLogger"].Version | Should -BeExactly "1.2.2"
            [String]$script:Pin["OZOFiles"].Version | Should -BeExactly "1.4.0"
            $Run = Invoke-Child -Exe $script:Exe -ModuleFolders $script:GoodFolders
            $Run.Out | Should -Match ("(?m)^STUB MODULE OZO 1\.11\.0 " + [Regex]::Escape($script:PinBase["OZO"]) + "\s*$")
            $Run.Out | Should -Match ("(?m)^STUB MODULE OZOFiles 1\.4\.0 " + [Regex]::Escape($script:PinBase["OZOFiles"]) + "\s*$")
            $Run.Out | Should -Match ("(?m)^STUB MODULE OZOLogger 1\.2\.2 " + [Regex]::Escape((Join-Path -Path $script:LoggerFolder -ChildPath "OZOLogger\1.2.2")) + "\s*$")
            # One copy of each and no more: OZOFiles' own requirement was met by the OZOLogger already loaded
            @($Run.Lines | Where-Object { $_ -clike "STUB MODULE *" }).Count | Should -Be 3
            $Run.Out | Should -Match "(?m)^LOG Information: Summary: Satisfied\. All prerequisites are satisfied\."
            $Run.Out | Should -Match "(?m)^LOG Information: Process complete\.\s*$"
            # The stubs ran, not real commands standing in for them
            $Run.Out | Should -Match "(?m)^STUB CALLED Get-WindowsOptionalFeature\s*$"
            $Run.Out | Should -Match "(?m)^STUB CALLED Get-VMSwitch\s*$"
            $Run.Out | Should -Not -Match "STUB: unexpected"
            $Run.Code | Should -Be 0
        }
        It "RQ2 <HostName>: exits 3010 when a restart is needed, with the exact OZO and OZOFiles loaded by #Requires" {
            $Run = Invoke-Child -Exe $script:Exe -ModuleFolders $script:GoodFolders -Feature "EnablePending"
            $Run.Out | Should -Match ("(?m)^STUB MODULE OZO 1\.11\.0 " + [Regex]::Escape($script:PinBase["OZO"]) + "\s*$")
            $Run.Out | Should -Match "(?m)^LOG Warning: Feature: RestartRequired\. "
            $Run.Out | Should -Match "(?m)^LOG Warning: Summary: RestartRequired\. "
            $Run.Out | Should -Match "(?m)^STUB CALLED Get-WindowsOptionalFeature\s*$"
            $Run.Out | Should -Not -Match "STUB: unexpected"
            $Run.Code | Should -Be 3010
        }
        It "RQ3 <HostName>: exits 1 when a step fails, with the exact OZO and OZOFiles loaded by #Requires" {
            $Run = Invoke-Child -Exe $script:Exe -ModuleFolders $script:GoodFolders -Feature "Superseded"
            $Run.Out | Should -Match ("(?m)^STUB MODULE OZOFiles 1\.4\.0 " + [Regex]::Escape($script:PinBase["OZOFiles"]) + "\s*$")
            $Run.Out | Should -Match "(?m)^LOG Error: Feature: Failed\. "
            $Run.Out | Should -Match "(?m)^LOG Error: Summary: Failed\. "
            $Run.Out | Should -Not -Match "STUB: unexpected"
            $Run.Code | Should -Be 1
        }
        It "RQ5 <HostName>: exits 1, not 0, when an exception escapes the runner, such as a failing logger (1.0.3)" {
            # The bad logger throws in Run() before its own Try; 1.0.2 printed the error, carried on and exited 0
            $Folders = @($script:Pin["OZO"].ModuleFolder, $script:BadLoggerFolder, $script:Pin["OZOFiles"].ModuleFolder)
            $Run = Invoke-Child -Exe $script:Exe -ModuleFolders $Folders
            # The child loaded the bad logger and the exact modules, so the failure is the injected one
            $Run.Out | Should -Match ("(?m)^STUB MODULE OZOLogger 1\.2\.2 " + [Regex]::Escape((Join-Path -Path $script:BadLoggerFolder -ChildPath "OZOLogger\1.2.2")) + "\s*$")
            $Run.Out | Should -Match ("(?m)^STUB MODULE OZO 1\.11\.0 " + [Regex]::Escape($script:PinBase["OZO"]) + "\s*$")
            $Run.Out | Should -Match "injected logger failure"
            # The run stopped there: no step ran and the runner never finished
            $Run.Out | Should -Not -Match "(?m)^STUB CALLED Get-WindowsOptionalFeature\s*$"
            $Run.Out | Should -Not -Match "(?m)^LOG \w+: Process complete\.\s*$"
            $Run.Out | Should -Not -Match "STUB: unexpected"
            $Run.Code | Should -Be 1
        }
        It "RQ6 <HostName>: loads the exact versions, not the newer OZO 1.11.1, OZOLogger 1.2.3 and OZOFiles 1.4.1 that come first in the module path, which 1.0.4 loaded (1.0.5)" {
            $Run = Invoke-Child -Exe $script:Exe -ModuleFolders ($script:NewerFolders + $script:GoodFolders)
            $Run.Out | Should -Match ("(?m)^STUB MODULE OZO 1\.11\.0 " + [Regex]::Escape($script:PinBase["OZO"]) + "\s*$")
            $Run.Out | Should -Match ("(?m)^STUB MODULE OZOFiles 1\.4\.0 " + [Regex]::Escape($script:PinBase["OZOFiles"]) + "\s*$")
            $Run.Out | Should -Match ("(?m)^STUB MODULE OZOLogger 1\.2\.2 " + [Regex]::Escape((Join-Path -Path $script:LoggerFolder -ChildPath "OZOLogger\1.2.2")) + "\s*$")
            # No newer copy beside them: with OZOFiles ahead of OZOLogger in #Requires, OZOFiles would bring in OZOLogger 1.2.3 as well
            @($Run.Lines | Where-Object { $_ -clike "STUB MODULE *" }).Count | Should -Be 3
            $Run.Out | Should -Match "(?m)^LOG Information: Summary: Satisfied\. All prerequisites are satisfied\."
            $Run.Out | Should -Not -Match "STUB: unexpected"
            $Run.Code | Should -Be 0
        }
        It "RQ7 <HostName>: keeps exit code <_> under -File with the three real modules loaded by #Requires, a newer OZOLogger also present (1.0.5)" -ForEach @(1, 3010) {
            # The script's own #Requires line in a script that only exits; a module can make such an exit report 0 (powershell-pitfalls.md), and only the real modules can show these three don't
            $Folders = @($script:OtherFolder["OZOLogger 1.2.3"], $script:Pin["OZO"].ModuleFolder, $script:Pin["OZOLogger"].ModuleFolder, $script:Pin["OZOFiles"].ModuleFolder)
            $Run = Invoke-Child -Exe $script:Exe -ModuleFolders $Folders -File $script:ExitCodeScript -FileArguments @("-Code", [String]$_)
            $Run.Out | Should -Match ("(?m)^REAL MODULE OZO 1\.11\.0 " + [Regex]::Escape($script:PinBase["OZO"]) + "\s*$")
            $Run.Out | Should -Match ("(?m)^REAL MODULE OZOLogger 1\.2\.2 " + [Regex]::Escape($script:PinBase["OZOLogger"]) + "\s*$")
            $Run.Out | Should -Match ("(?m)^REAL MODULE OZOFiles 1\.4\.0 " + [Regex]::Escape($script:PinBase["OZOFiles"]) + "\s*$")
            # Only the exact OZOLogger: the real OZOFiles' requirement was met by it, so the newer one wasn't loaded
            @($Run.Lines | Where-Object { $_ -clike "REAL MODULE *" }).Count | Should -Be 3
            $Run.Code | Should -Be $_
        }
    }
    Context "without an exact version" {
        It "RQ4 <HostName>: refuses to run, exiting 1, with <Name> <Exact> replaced by <Instead>" -ForEach @(
            @{ Name = "OZO"; Exact = "1.11.0"; Instead = "only the newer 1.11.1, which 1.0.4 accepted"; Other = "OZO 1.11.1" }
            @{ Name = "OZOLogger"; Exact = "1.2.2"; Instead = "only the newer 1.2.3, which 1.0.4 accepted"; Other = "OZOLogger 1.2.3" }
            @{ Name = "OZOFiles"; Exact = "1.4.0"; Instead = "only the newer 1.4.1, which 1.0.4 accepted"; Other = "OZOFiles 1.4.1" }
            @{ Name = "OZO"; Exact = "1.11.0"; Instead = "only the older 1.10.0, which 1.0.4 accepted"; Other = "OZO 1.10.0" }
            @{ Name = "OZOLogger"; Exact = "1.2.2"; Instead = "only the older 1.2.1, which 1.0.4 accepted"; Other = "OZOLogger 1.2.1" }
            @{ Name = "OZOFiles"; Exact = "1.4.0"; Instead = "only the older 1.3.0, which 1.0.4 accepted"; Other = "OZOFiles 1.3.0" }
            @{ Name = "OZO"; Exact = "1.11.0"; Instead = "nothing"; Other = "" }
            @{ Name = "OZOLogger"; Exact = "1.2.2"; Instead = "nothing"; Other = "" }
            @{ Name = "OZOFiles"; Exact = "1.4.0"; Instead = "nothing"; Other = "" }
        ) {
            # The good folders, with this module's folder replaced by the other version's, or left out
            $Set = [Ordered]@{ OZO = $script:Pin["OZO"].ModuleFolder; OZOLogger = $script:LoggerFolder; OZOFiles = $script:Pin["OZOFiles"].ModuleFolder }
            If ($Other -eq "") { $Set.Remove($Name) } Else { $script:OtherFolder[$Other] | Should -Not -BeNullOrEmpty; $Set[$Name] = $script:OtherFolder[$Other] }
            $Folders = @($Set.Values)
            # Skip only when this host has exactly this version where the child finds it: any other installed version, newer or older, is refused like the fake one, so the test still runs
            $Elsewhere = @(Get-ExactCopyElsewhere -View $script:View -Name $Name -Version ([Version]$Exact))
            If ($Elsewhere.Count -gt 0) { Set-ItResult -Skipped -Because ($Name + " " + $Exact + " is installed where the child finds it, so its #Requires is met: " + ($Elsewhere -join "; ")); return }
            $Run = Invoke-Child -Exe $script:Exe -ModuleFolders $Folders
            # Nothing of the script ran
            $Run.Out | Should -Not -Match "(?m)^(LOG|STUB MODULE|STUB CALLED) "
            # The refusal is #Requires' own; Windows PowerShell 5.1 wraps the message at the console width, so match it with every run of white space made one space
            $Flat = $Run.Out -replace '\s+', ' '
            $Flat | Should -Match 'cannot be run because the following modules that are specified by the "#requires" statements of the script are missing: '
            # It names the module, case-sensitively, because a case-insensitive "OZO" also matches the file name in any error's position line; 5.1 lists the missing modules and names no version, 7 names the module and the exact version
            If ($Key -eq "51") {
                $Flat | Should -CMatch ("are missing: " + [Regex]::Escape($Name) + "\.")
            } Else {
                $Flat | Should -CMatch ("are missing: The module '" + [Regex]::Escape($Name) + "' cannot be found with RequiredVersion '" + [Regex]::Escape($Exact) + "'")
            }
            $Run.Code | Should -Be 1
        }
    }
}

Describe "The skip rules of these tests, checked with made-up views of what a child finds (1.0.5)" {
    BeforeAll {
        # A folder outside the tests' own folders, with a name nothing real has; the helpers only compare paths, so nothing is created
        $script:Outside = "C:\OZO.Test.Elsewhere\Modules"
        # Return a module base for a made-up copy: in the TestDrive folder of fakes, in the folder the tags were extracted to, or outside both
        Function Get-MadeUpBase {
            Param ([String]$Where, [String]$Name, [String]$Version)
            Switch ($Where) {
                "TestDrive" { return (Join-Path -Path $script:Root -ChildPath ("Made-Up\" + $Name + "\" + $Version)) }
                "PinnedRoot" { return (Join-Path -Path $script:OZOPinnedModuleRoot -ChildPath ($Name + "\" + $Name)) }
                "Outside" { return ($script:Outside + "\" + $Name + "\" + $Version) }
                default { throw ("Unknown place: " + $Where) }
            }
        }
        # Return a made-up copy, shaped like the ones Get-ChildModuleView returns
        Function New-MadeUpCopy {
            [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper; it returns an object and changes nothing.')]
            [CmdletBinding()]
            Param ([String]$Where, [String]$Name, [String]$Version)
            return [PSCustomObject]@{ Name = $Name; Version = [Version]$Version; ModuleBase = (Get-MadeUpBase -Where $Where -Name $Name -Version $Version) }
        }
        # Return a version just above or below a pinned one, so these tests follow the table in OZOTestModules.ps1 when a pin moves
        Function Get-PinNeighbour {
            Param ([String]$Name, [ValidateSet("above", "below")][String]$Direction)
            $Exact = $script:Pin[$Name].Version
            # The next patch version above; below, the patch version before it, or the minor version before it when the patch number is 0 (1.11.0 gives 1.10.0)
            If ($Direction -eq "above") { return ([Version]::new($Exact.Major, $Exact.Minor, ($Exact.Build + 1))).ToString() }
            If ($Exact.Build -gt 0) { return ([Version]::new($Exact.Major, $Exact.Minor, ($Exact.Build - 1))).ToString() }
            If ($Exact.Minor -gt 0) { return ([Version]::new($Exact.Major, ($Exact.Minor - 1), 0)).ToString() }
            return ([Version]::new(($Exact.Major - 1), 0, 0)).ToString()
        }
    }
    Context "Test-OwnFolder" {
        It "is True for <Case>" -ForEach @(
            @{ Case = "the TestDrive folder of fakes itself"; Where = "Root"; Suffix = "" }
            @{ Case = "that folder with a trailing backslash"; Where = "Root"; Suffix = "\" }
            @{ Case = "a folder inside it"; Where = "Root"; Suffix = "\Logger\OZOLogger\9.8.7" }
            @{ Case = "the folder the tags were extracted to"; Where = "PinnedRoot"; Suffix = "" }
            @{ Case = "a folder inside that one"; Where = "PinnedRoot"; Suffix = "\OZO\OZO" }
        ) {
            $Base = $(If ($Where -eq "Root") { $script:Root } Else { $script:OZOPinnedModuleRoot })
            Test-OwnFolder -Path ($Base + $Suffix) | Should -BeTrue
            # Windows paths don't differ by case
            Test-OwnFolder -Path ($Base + $Suffix).ToUpperInvariant() | Should -BeTrue
        }
        It "is False for <Case>" -ForEach @(
            @{ Case = "a folder outside both"; Where = "Outside"; Suffix = "\OZO\9.8.7" }
            @{ Case = "the parent of the TestDrive folder of fakes"; Where = "RootParent"; Suffix = "" }
            @{ Case = "a folder beside the TestDrive folder of fakes whose name only starts with its name"; Where = "Root"; Suffix = ".Other\OZO\9.8.7" }
            @{ Case = "a folder beside the extracted tags whose name only starts with that folder's name"; Where = "PinnedRoot"; Suffix = "0\OZO\OZO" }
        ) {
            $Base = $(Switch ($Where) { "Root" { $script:Root } "PinnedRoot" { $script:OZOPinnedModuleRoot } "RootParent" { Split-Path -Path $script:Root -Parent } default { $script:Outside } })
            Test-OwnFolder -Path ($Base + $Suffix) | Should -BeFalse
        }
    }
    Context "Get-ExactCopyElsewhere, the rule that skips a refusal test" {
        It "returns the copy of exactly this version outside the tests' folders, so the refusal test skips and names it" {
            $MadeUp = [PSCustomObject]@{ Folders = @($script:Outside); Copies = @(New-MadeUpCopy -Where "Outside" -Name "OZO" -Version "9.8.7") }
            $Found = @(Get-ExactCopyElsewhere -View $MadeUp -Name "OZO" -Version ([Version]"9.8.7"))
            $Found.Count | Should -Be 1
            $Found[0] | Should -BeExactly "C:\OZO.Test.Elsewhere\Modules\OZO\9.8.7"
        }
        It "returns nothing, so the refusal test runs, when the only copy is <Case>" -ForEach @(
            @{ Case = "a newer version outside the tests' folders"; Where = "Outside"; CopyName = "OZO"; CopyVersion = "9.8.8" }
            @{ Case = "an older version outside the tests' folders"; Where = "Outside"; CopyName = "OZO"; CopyVersion = "9.8.6" }
            @{ Case = "the same version with a fourth part outside the tests' folders"; Where = "Outside"; CopyName = "OZO"; CopyVersion = "9.8.7.1" }
            @{ Case = "another module of this version outside the tests' folders"; Where = "Outside"; CopyName = "OZOFiles"; CopyVersion = "9.8.7" }
            @{ Case = "this version in the TestDrive folder of fakes"; Where = "TestDrive"; CopyName = "OZO"; CopyVersion = "9.8.7" }
            @{ Case = "this version in the folder the tags were extracted to"; Where = "PinnedRoot"; CopyName = "OZO"; CopyVersion = "9.8.7" }
        ) {
            $MadeUp = [PSCustomObject]@{ Folders = @($script:Outside); Copies = @(New-MadeUpCopy -Where $Where -Name $CopyName -Version $CopyVersion) }
            @(Get-ExactCopyElsewhere -View $MadeUp -Name "OZO" -Version ([Version]"9.8.7")).Count | Should -Be 0
        }
        It "returns nothing when the child finds no copy at all" {
            $MadeUp = [PSCustomObject]@{ Folders = @($script:Outside); Copies = @() }
            @(Get-ExactCopyElsewhere -View $MadeUp -Name "OZO" -Version ([Version]"9.8.7")).Count | Should -Be 0
        }
        It "returns only the exact copies outside the tests' folders from a view that holds every kind" {
            $MadeUp = [PSCustomObject]@{ Folders = @($script:Outside); Copies = @(
                New-MadeUpCopy -Where "Outside" -Name "OZO" -Version "9.8.8"
                New-MadeUpCopy -Where "TestDrive" -Name "OZO" -Version "9.8.7"
                New-MadeUpCopy -Where "Outside" -Name "OZO" -Version "9.8.7"
                New-MadeUpCopy -Where "PinnedRoot" -Name "OZO" -Version "9.8.7"
                New-MadeUpCopy -Where "Outside" -Name "OZOFiles" -Version "9.8.7"
                [PSCustomObject]@{ Name = "OZO"; Version = [Version]"9.8.7"; ModuleBase = "C:\OZO.Test.Second\Modules\OZO\9.8.7" }
                New-MadeUpCopy -Where "Outside" -Name "OZO" -Version "9.8.6"
            ) }
            $Found = @(Get-ExactCopyElsewhere -View $MadeUp -Name "OZO" -Version ([Version]"9.8.7"))
            $Found.Count | Should -Be 2
            $Found[0] | Should -BeExactly "C:\OZO.Test.Elsewhere\Modules\OZO\9.8.7"
            $Found[1] | Should -BeExactly "C:\OZO.Test.Second\Modules\OZO\9.8.7"
        }
    }
    Context "Get-ExactCopyAhead, the rule that skips the tests that check where the modules came from" {
        BeforeAll {
            # The tests' own folders as a child is given them, and made-up folders a child might search before and after them
            $script:OwnFolders = @($script:Pin["OZO"].ModuleFolder, $script:LoggerFolder, $script:Pin["OZOFiles"].ModuleFolder)
            $script:Before = "C:\OZO.Test.Before\Modules"
            $script:After = "C:\OZO.Test.After\Modules"
        }
        It "returns the exact <_> in a folder searched before the tests' folders, as a PowerShell 7 child has it" -ForEach @("OZO", "OZOLogger", "OZOFiles") {
            $Exact = $script:Pin[$_].Version.ToString()
            $Base = $script:Before + "\" + $_ + "\" + $Exact
            $MadeUp = [PSCustomObject]@{ Folders = @($script:Before) + $script:OwnFolders + @($script:After); Copies = @([PSCustomObject]@{ Name = $_; Version = [Version]$Exact; ModuleBase = $Base }) }
            $Found = @(Get-ExactCopyAhead -View $MadeUp)
            $Found.Count | Should -Be 1
            $Found[0] | Should -BeExactly $Base
        }
        It "returns nothing for the exact <_> in a folder searched after the tests' folders, as a Windows PowerShell 5.1 child has it" -ForEach @("OZO", "OZOLogger", "OZOFiles") {
            $Exact = $script:Pin[$_].Version.ToString()
            $MadeUp = [PSCustomObject]@{ Folders = @($script:Before) + $script:OwnFolders + @($script:After); Copies = @([PSCustomObject]@{ Name = $_; Version = [Version]$Exact; ModuleBase = ($script:After + "\" + $_ + "\" + $Exact) }) }
            @(Get-ExactCopyAhead -View $MadeUp).Count | Should -Be 0
        }
        It "returns nothing for <ModuleName> one version <Direction> the exact one, in a folder searched before the tests' folders" -ForEach @(
            @{ ModuleName = "OZO"; Direction = "above" }
            @{ ModuleName = "OZOLogger"; Direction = "above" }
            @{ ModuleName = "OZOFiles"; Direction = "above" }
            @{ ModuleName = "OZO"; Direction = "below" }
            @{ ModuleName = "OZOLogger"; Direction = "below" }
            @{ ModuleName = "OZOFiles"; Direction = "below" }
        ) {
            $Near = Get-PinNeighbour -Name $ModuleName -Direction $Direction
            $Near | Should -Not -Be $script:Pin[$ModuleName].Version.ToString()
            $MadeUp = [PSCustomObject]@{ Folders = @($script:Before) + $script:OwnFolders; Copies = @([PSCustomObject]@{ Name = $ModuleName; Version = [Version]$Near; ModuleBase = ($script:Before + "\" + $ModuleName + "\" + $Near) }) }
            @(Get-ExactCopyAhead -View $MadeUp).Count | Should -Be 0
        }
        It "returns nothing for the tests' own exact copies, though the child finds them" {
            $MadeUp = [PSCustomObject]@{ Folders = @($script:Before) + $script:OwnFolders; Copies = @(
                [PSCustomObject]@{ Name = "OZO"; Version = $script:Pin["OZO"].Version; ModuleBase = $script:PinBase["OZO"] }
                [PSCustomObject]@{ Name = "OZOLogger"; Version = $script:Pin["OZOLogger"].Version; ModuleBase = (Join-Path -Path $script:LoggerFolder -ChildPath ("OZOLogger\" + $script:Pin["OZOLogger"].Version)) }
                [PSCustomObject]@{ Name = "OZOFiles"; Version = $script:Pin["OZOFiles"].Version; ModuleBase = $script:PinBase["OZOFiles"] }
            ) }
            @(Get-ExactCopyAhead -View $MadeUp).Count | Should -Be 0
        }
        It "returns nothing for an exact copy in a folder the child doesn't search, whose name only starts with the first folder's name" {
            $Exact = $script:Pin["OZO"].Version.ToString()
            $MadeUp = [PSCustomObject]@{ Folders = @($script:Before) + $script:OwnFolders; Copies = @([PSCustomObject]@{ Name = "OZO"; Version = [Version]$Exact; ModuleBase = ($script:Before + ".Other\OZO\" + $Exact) }) }
            @(Get-ExactCopyAhead -View $MadeUp).Count | Should -Be 0
        }
        It "returns nothing when the tests' folders come first" {
            $Exact = $script:Pin["OZOFiles"].Version.ToString()
            $MadeUp = [PSCustomObject]@{ Folders = $script:OwnFolders + @($script:After); Copies = @([PSCustomObject]@{ Name = "OZOFiles"; Version = [Version]$Exact; ModuleBase = ($script:After + "\OZOFiles\" + $Exact) }) }
            @(Get-ExactCopyAhead -View $MadeUp).Count | Should -Be 0
        }
        It "throws, so the test fails and never skips, when the child searches none of the tests' folders" {
            $Exact = $script:Pin["OZO"].Version.ToString()
            $MadeUp = [PSCustomObject]@{ Folders = @($script:Before, $script:After); Copies = @([PSCustomObject]@{ Name = "OZO"; Version = [Version]$Exact; ModuleBase = ($script:Before + "\OZO\" + $Exact) }) }
            { Get-ExactCopyAhead -View $MadeUp } | Should -Throw -ExpectedMessage "The child doesn't search the tests' module folders: C:\OZO.Test.Before\Modules; C:\OZO.Test.After\Modules"
        }
    }
}

Describe "The module setup of these tests, when it fails (OZOTestModules.ps1)" {
    It "removes its folder in the temporary folder and still reports the failure, here Git missing from the PATH" {
        # A child of this PowerShell dot-sources the setup with a PATH that holds only the system folder, so git.exe isn't found; the setup has created its folder by then. Before the fix the folder stayed, one for each failed run
        $Setup = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath "..\Support\OZOTestModules.ps1")).ProviderPath
        $Probe = Join-Path -Path $TestDrive -ChildPath "OZO.Test.SetupFailure.ps1"
        [System.IO.File]::WriteAllText($Probe, ((@(
            'Param ([String]$Setup)'
            'Try { . $Setup } Catch { [Console]::WriteLine("SETUP-THREW " + $_.Exception.Message) }'
            '[Console]::WriteLine("SETUP-ROOT " + $script:OZOPinnedModuleRoot)'
            '[Console]::WriteLine("SETUP-ROOT-EXISTS " + (Test-Path -LiteralPath $script:OZOPinnedModuleRoot))'
        ) -join "`r`n") + "`r`n"), [System.Text.Encoding]::ASCII)
        $Exe = (Get-Process -Id $PID).Path
        $SavedPath = [Environment]::GetEnvironmentVariable("PATH", "Process")
        $Left = ""
        Try {
            [Environment]::SetEnvironmentVariable("PATH", [Environment]::SystemDirectory, "Process")
            # Standard error is merged so a failure shows in the output; a 5.1 child's stderr can become an ErrorRecord, so keep the preference at Continue
            $ErrorActionPreference = "Continue"
            $Lines = @(& $Exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $Probe -Setup $Setup 2>&1 | ForEach-Object { [String]$_ })
        } Finally {
            [Environment]::SetEnvironmentVariable("PATH", $SavedPath, "Process")
        }
        Try {
            $Out = $Lines -join "`n"
            # The child's folder is named by the child's process ID, so it is another one than this run's
            $RootLine = @($Lines | Where-Object { $_ -clike "SETUP-ROOT *" })
            $RootLine.Count | Should -Be 1 -Because $Out
            $Left = $RootLine[0].Substring(11).Trim()
            (Split-Path -Path $Left -Leaf) | Should -Match '^OZO\.Test\.ImplementPrerequisites\.\d+$'
            $Left | Should -Not -Be $script:OZOPinnedModuleRoot
            # The setup failed for the reason arranged, and said so
            $Out | Should -Match "(?m)^SETUP-THREW The tests need Git \(git\.exe on the PATH\)"
            # Its folder is gone
            $Out | Should -Match "(?m)^SETUP-ROOT-EXISTS False\s*$"
            Test-Path -LiteralPath $Left | Should -BeFalse
        } Finally {
            # Determine if a failing setup left its folder; only a folder with the setup's own kind of name, and never this run's
            If ($Left -ne "" -and $Left -ne $script:OZOPinnedModuleRoot -and (Split-Path -Path $Left -Leaf) -match '^OZO\.Test\.ImplementPrerequisites\.\d+$' -and (Test-Path -LiteralPath $Left -PathType Container) -eq $true) {
                # Folder was left; remove it, so this test leaves nothing behind when it fails
                Remove-Item -LiteralPath $Left -Recurse -Force -ErrorAction Stop
            }
        }
    }
}
