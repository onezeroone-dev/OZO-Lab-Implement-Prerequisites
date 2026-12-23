BeforeAll {
    # Load the test doubles, which import the development OZO and OZOFiles modules and refuse an elevated session
    . (Join-Path -Path $PSScriptRoot -ChildPath "..\Support\OZOTestDoubles.ps1")
    $script:ScriptPath = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath "..\..\ozo-lab-implement-prerequisites.ps1")).ProviderPath
    $script:Lines = [System.IO.File]::ReadAllLines($script:ScriptPath)
    $script:DevOZOBase = Split-Path -Path $script:OZODevModule["OZO"].Manifest -Parent
    $script:DevOZOFilesBase = Split-Path -Path $script:OZODevModule["OZOFiles"].Manifest -Parent
    # Read each development module's version from its manifest, so the tests follow its releases, and the minimum the script's #Requires asks for, which that version must meet
    $script:DevModuleVersion = @{}
    $script:RequiredModuleMinimum = @{}
    ForEach ($ModuleName in @("OZO", "OZOFiles")) { $script:DevModuleVersion[$ModuleName] = [Version](Import-PowerShellDataFile -LiteralPath $script:OZODevModule[$ModuleName].Manifest).ModuleVersion }
    ForEach ($Module in [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null).ScriptRequirements.RequiredModules) { $script:RequiredModuleMinimum[$Module.Name] = $Module.Version }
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
    $script:LoggerFolder = New-FakeModule -Folder "Logger" -Name "OZOLogger" -Version "1.2.1" -Guid "bfac40de-f4c1-4607-b0e6-ebd1ce8ca9a3" -Body 'Function New-OZOLogger { $Logger = [PSCustomObject]@{}; $Logger | Add-Member -MemberType ScriptMethod -Name Write -Value { Param ([String]$Message, [String]$Level) [Console]::WriteLine("LOG " + $Level + ": " + $Message) }; $Logger }'
    # A fake OZOLogger whose Write throws a .NET exception for the start message, before Run()'s own Try, and prints every other message; 1.0.2 exited 0 when that exception escaped (1.0.3)
    $script:BadLoggerFolder = New-FakeModule -Folder "BadLogger" -Name "OZOLogger" -Version "1.2.1" -Guid "bfac40de-f4c1-4607-b0e6-ebd1ce8ca9a3" -Body 'Function New-OZOLogger { $Logger = [PSCustomObject]@{}; $Logger | Add-Member -MemberType ScriptMethod -Name Write -Value { Param ([String]$Message, [String]$Level) If ($Message -like "Process starting*") { throw [System.InvalidOperationException]::new("injected logger failure") }; [Console]::WriteLine("LOG " + $Level + ": " + $Message) }; $Logger }'
    # The versions just below the minimums, so a test that passes on an older minimum can't pass by accident; 1.9.1 is the OZO version that 1.0.0 required
    $script:OldOZOFolder = New-FakeModule -Folder "OldOZO" -Name "OZO" -Version "1.9.1" -Guid "c3ef00b7-bd75-482f-bbe1-9291799943b9" -Body 'Function Get-OZOFakeOld { "old" }'
    $script:OldOZOFilesFolder = New-FakeModule -Folder "OldOZOFiles" -Name "OZOFiles" -Version "1.2.0" -Guid "00000000-0000-0000-0000-0000000000f1" -Body 'Function Test-OZOPath { $true }'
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

    # Run a PowerShell child with the given module folders and Hyper-V feature state; return its output lines and exit code
    Function Invoke-Child {
        Param ([String]$Exe, [String[]]$ModuleFolders, [String]$Feature = "Enabled", [String[]]$Command = @())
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
                $Lines = @(& $Exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $script:Child @script:Arguments 2>&1 | ForEach-Object { [String]$_ })
            }
            $Code = $LASTEXITCODE
        } Finally {
            ForEach ($Key in $Saved.Keys) { [Environment]::SetEnvironmentVariable($Key, $Saved[$Key], "Process") }
        }
        return [PSCustomObject]@{ Out = ($Lines -join "`n"); Lines = $Lines; Code = $Code }
    }
    # Return the folders, among those the child really searches, that hold a copy of the module at or above the minimum outside the given folders (powershell-pitfalls.md: ask the child for its PSModulePath)
    Function Get-QualifyingCopy {
        Param ([String]$Exe, [String[]]$ModuleFolders, [String]$Name, [String]$Minimum)
        # Ask the child; each copy's folder follows a marker, so a warning or other output can't pass for a copy, and a failure stops the probe with a nonzero exit code
        $Probe = Invoke-Child -Exe $Exe -ModuleFolders $ModuleFolders -Command @(("`$ErrorActionPreference = 'Stop'; Get-Module -ListAvailable -Name " + $Name + " | Where-Object { `$_.Version -ge [Version]'" + $Minimum + "' } | ForEach-Object { 'QUALIFYING-COPY ' + `$_.ModuleBase }"))
        # Determine if the probe failed; a failed probe must fail the test, never skip it
        If ($Probe.Code -ne 0) {
            # Probe failed; throw with its output
            throw ("The module probe in the child exited with " + $Probe.Code + ": " + $Probe.Out)
        }
        # Return the folders from the marked lines only
        return @($Probe.Lines | Where-Object { $_ -clike "QUALIFYING-COPY *" } | ForEach-Object { $_.Substring(16).Trim() })
    }
}

AfterAll {
    Remove-OZOTestState
}

Describe "Module prerequisites and exit codes under #Requires, in a -File child (1.0.1 and 1.0.3)" -ForEach @(
    @{ HostName = "Windows PowerShell 5.1"; Key = "51" }
    @{ HostName = "PowerShell 7"; Key = "7" }
) {
    BeforeAll {
        $script:Exe = $(If ($Key -eq "51") { $script:PowerShell51 } Else { [String]($script:PowerShell7 | Select-Object -First 1) })
        $script:GoodFolders = @($script:LoggerFolder, (Split-Path -Path $script:DevOZOBase -Parent), (Split-Path -Path $script:DevOZOFilesBase -Parent))
    }
    BeforeEach {
        If ([String]::IsNullOrEmpty($script:Exe) -eq $true) { Set-ItResult -Skipped -Because "PowerShell 7 isn't installed" }
    }
    It "RQ1 <HostName>: loads the development OZO and OZOFiles through #Requires, never another copy, and exits 0 when every prerequisite is satisfied" {
        # The development copies meet the minimums the script's #Requires asks for
        ForEach ($ModuleName in @("OZO", "OZOFiles")) {
            $script:RequiredModuleMinimum[$ModuleName] | Should -Not -BeNullOrEmpty -Because ("the script's #Requires names " + $ModuleName + " with a minimum version")
            $script:DevModuleVersion[$ModuleName] | Should -BeGreaterOrEqual $script:RequiredModuleMinimum[$ModuleName]
        }
        $Run = Invoke-Child -Exe $script:Exe -ModuleFolders $script:GoodFolders
        $Run.Out | Should -Match ("(?m)^STUB MODULE OZO " + [Regex]::Escape([String]$script:DevModuleVersion["OZO"]) + " " + [Regex]::Escape($script:DevOZOBase) + "\s*$")
        $Run.Out | Should -Match ("(?m)^STUB MODULE OZOFiles " + [Regex]::Escape([String]$script:DevModuleVersion["OZOFiles"]) + " " + [Regex]::Escape($script:DevOZOFilesBase) + "\s*$")
        $Run.Out | Should -Match "(?m)^LOG Information: Summary: Satisfied\. All prerequisites are satisfied\."
        $Run.Out | Should -Match "(?m)^LOG Information: Process complete\.\s*$"
        # The stubs ran, not real commands standing in for them
        $Run.Out | Should -Match "(?m)^STUB CALLED Get-WindowsOptionalFeature\s*$"
        $Run.Out | Should -Match "(?m)^STUB CALLED Get-VMSwitch\s*$"
        $Run.Out | Should -Not -Match "STUB: unexpected"
        $Run.Code | Should -Be 0
    }
    It "RQ2 <HostName>: exits 3010 when a restart is needed, with OZO and OZOFiles loaded by #Requires" {
        $Run = Invoke-Child -Exe $script:Exe -ModuleFolders $script:GoodFolders -Feature "EnablePending"
        $Run.Out | Should -Match ("(?m)^STUB MODULE OZO " + [Regex]::Escape([String]$script:DevModuleVersion["OZO"]) + " ")
        $Run.Out | Should -Match "(?m)^LOG Warning: Feature: RestartRequired\. "
        $Run.Out | Should -Match "(?m)^LOG Warning: Summary: RestartRequired\. "
        $Run.Out | Should -Match "(?m)^STUB CALLED Get-WindowsOptionalFeature\s*$"
        $Run.Out | Should -Not -Match "STUB: unexpected"
        $Run.Code | Should -Be 3010
    }
    It "RQ3 <HostName>: exits 1 when a step fails, with OZO and OZOFiles loaded by #Requires" {
        $Run = Invoke-Child -Exe $script:Exe -ModuleFolders $script:GoodFolders -Feature "Superseded"
        $Run.Out | Should -Match ("(?m)^STUB MODULE OZOFiles " + [Regex]::Escape([String]$script:DevModuleVersion["OZOFiles"]) + " ")
        $Run.Out | Should -Match "(?m)^LOG Error: Feature: Failed\. "
        $Run.Out | Should -Match "(?m)^LOG Error: Summary: Failed\. "
        $Run.Out | Should -Not -Match "STUB: unexpected"
        $Run.Code | Should -Be 1
    }
    It "RQ4 <HostName>: refuses to run, exiting 1, with <Name> <Old> instead of <Minimum>, which 1.0.0 accepted" -ForEach @(
        @{ Name = "OZO"; Old = "1.9.1"; Minimum = "1.10.0" }
        @{ Name = "OZOFiles"; Old = "1.2.0"; Minimum = "1.3.0" }
    ) {
        If ($Name -eq "OZO") {
            $Folders = @($script:LoggerFolder, $script:OldOZOFolder, (Split-Path -Path $script:DevOZOFilesBase -Parent))
        } Else {
            $Folders = @($script:LoggerFolder, (Split-Path -Path $script:DevOZOBase -Parent), $script:OldOZOFilesFolder)
        }
        $Qualifying = @(Get-QualifyingCopy -Exe $script:Exe -ModuleFolders $Folders -Name $Name -Minimum $Minimum)
        If ($Qualifying.Count -gt 0) { Set-ItResult -Skipped -Because ($Name + " " + $Minimum + " or later is installed where the child finds it: " + ($Qualifying -join "; ")); return }
        $Run = Invoke-Child -Exe $script:Exe -ModuleFolders $Folders
        $Run.Out | Should -Not -Match "(?m)^(LOG|STUB MODULE) "
        # The refusal is #Requires' own, naming the module case-sensitively, because a case-insensitive "OZO" also matches the file name in any error's position line; 5.1 lists the missing modules, 7 names the module and its minimum
        $Run.Out | Should -Match "ScriptRequiresMissingModules|cannot be found with ModuleVersion"
        If ($Key -eq "51") {
            $Run.Out | Should -CMatch ("are missing: " + [Regex]::Escape($Name) + "\.")
        } Else {
            $Run.Out | Should -CMatch ("The module '" + [Regex]::Escape($Name) + "' cannot be found with ModuleVersion '" + [Regex]::Escape($Minimum) + "'")
        }
        $Run.Code | Should -Be 1
    }
    It "RQ5 <HostName>: exits 1, not 0, when an exception escapes the runner, such as a failing logger (1.0.3)" {
        # The bad logger throws in Run() before its own Try; 1.0.2 printed the error, carried on and exited 0
        $Folders = @($script:BadLoggerFolder, (Split-Path -Path $script:DevOZOBase -Parent), (Split-Path -Path $script:DevOZOFilesBase -Parent))
        $Run = Invoke-Child -Exe $script:Exe -ModuleFolders $Folders
        # The child loaded the bad logger and the development modules, so the failure is the injected one
        $Run.Out | Should -Match ("(?m)^STUB MODULE OZOLogger 1\.2\.1 " + [Regex]::Escape((Join-Path -Path $script:BadLoggerFolder -ChildPath "OZOLogger\1.2.1")) + "\s*$")
        $Run.Out | Should -Match ("(?m)^STUB MODULE OZO " + [Regex]::Escape([String]$script:DevModuleVersion["OZO"]) + " ")
        $Run.Out | Should -Match "injected logger failure"
        # The run stopped there: no step ran and the runner never finished
        $Run.Out | Should -Not -Match "(?m)^STUB CALLED Get-WindowsOptionalFeature\s*$"
        $Run.Out | Should -Not -Match "(?m)^LOG \w+: Process complete\.\s*$"
        $Run.Out | Should -Not -Match "STUB: unexpected"
        $Run.Code | Should -Be 1
    }
}
