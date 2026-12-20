BeforeAll {
    # Load the test doubles and write the script copy that runs unelevated
    . (Join-Path -Path $PSScriptRoot -ChildPath "..\Support\OZOTestDoubles.ps1")
    $script:ScriptUnderTest = New-OZOScriptUnderTest
    # Make every unmocked state-changing command throw, then check that the specific mocks reach the class methods
    Add-OZOTestFailClosedMock
    Add-OZOTestMock
    Assert-OZOTestMockReach -Path $script:ScriptUnderTest
    Restore-OZOTestEnvironmentVariable
    # Invoke-Run function; runs the script with parameters and returns the results and exit code
    Function Invoke-Run {
        Param ([Hashtable]$Parameters)
        Invoke-OZOScriptUnderTest -Path $script:ScriptUnderTest -Parameters $Parameters
    }
    # Get-Step function; returns the result of one step
    Function Get-Step {
        Param ($Run, [String]$Step)
        $Run.Results | Where-Object { $_.Step -eq $Step }
    }
}

AfterAll {
    # Remove the global fake host
    Remove-OZOTestState
}

Describe "ozo-lab-implement-prerequisites" {
    BeforeEach {
        Add-OZOTestMock
    }
    AfterEach {
        Restore-OZOTestEnvironmentVariable
    }

    Describe "Results and step order" {
        It "runs the customization steps in order on a fresh host and exits with 0" {
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Customization)
            $Run.Steps | Should -Be @("Environment", "Feature", "LocalGroup", "ADK", "LabResources", "EvaluationISOs", "LinuxISOs", "Network", "Summary")
            (Get-Step $Run "Summary").Status | Should -Be "Satisfied"
            $Run.ExitCode | Should -Be 0
            Get-OZOTestLogMessage -Level Error | Should -BeNullOrEmpty
        }
        It "runs the installation steps in order and exits with 0" {
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            $Run.Steps | Should -Be @("Environment", "Feature", "LocalGroup", "CustomISOs", "Network", "Summary")
            $Run.ExitCode | Should -Be 0
        }
        It "writes OZOLabPrerequisiteResult objects with Step, Status and Message in that order" {
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            $Run.Results[0].PSObject.TypeNames[0] | Should -Be "OZOLabPrerequisiteResult"
            @($Run.Results[0].PSObject.Properties.Name) | Should -Be @("Step", "Status", "Message")
        }
        It "never calls a customization command in installation mode" {
            $null = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            ForEach ($Command in @("Save-OZODownload", "Invoke-RestMethod", "Start-Process", "Expand-Archive")) {
                Should -Invoke -CommandName $Command -Times 0 -Exactly
            }
            Should -Invoke -CommandName Get-AuthenticodeSignature -ModuleName OZO -Times 0 -Exactly
        }
        It "points each mode to its own next step" -ForEach @(
            @{ Mode = "Customization"; Pattern = "ozo-lab-customize-isos" }
            @{ Mode = "Installation"; Pattern = "ozo-lab-create-vms -AD" }
            @{ Mode = "Installation"; Pattern = "ozo-lab-create-vms -Linux" }
        ) {
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode $Mode)
            (Get-Step $Run "Summary").Message | Should -Match ([Regex]::Escape($Pattern))
        }
        It "regression: links each mode's next step to its canonical page, not a redirect (Commela)" -ForEach @(
            @{ Mode = "Customization"; Url = "https://onezeroone.dev/ozo-lab-part-ii-customize-the-installer-isos/" }
            @{ Mode = "Installation"; Url = "https://onezeroone.dev/ozo-lab-part-iii-create-the-virtual-machines/" }
        ) {
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode $Mode)
            (Get-Step $Run "Summary").Message | Should -Match ([Regex]::Escape($Url))
        }
        It "is idempotent: a second customization run changes nothing and exits with 0" {
            $Parameters = New-OZOTestEnvironment -Mode Customization
            (Get-OZOTestState).Acl = (New-OZOTestAdminOnlyAcl)
            $First = Invoke-Run -Parameters $Parameters
            $First.ExitCode | Should -Be 0
            $Second = Invoke-Run -Parameters $Parameters
            $Second.ExitCode | Should -Be 0
            @($Second.Results | Where-Object { $_.Status -ne "Satisfied" }).Count | Should -Be 0
            # One ADK installer, one release archive and four ISOs
            Should -Invoke -CommandName Save-OZODownload -Times 6 -Exactly
            Should -Invoke -CommandName Start-Process -Times 1 -Exactly
        }
    }

    Describe "Unexpected errors" {
        It "regression: records an unexpected error as a failed step, writes the summary and exits with 1" {
            Mock -CommandName Get-OZOUserInteractive -MockWith { throw "Injected unexpected failure" }
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            (Get-Step $Run "Unexpected").Status | Should -Be "Failed"
            (Get-Step $Run "Unexpected").Message | Should -Match "Injected unexpected failure"
            (Get-Step $Run "Summary").Status | Should -Be "Failed"
            $Run.ExitCode | Should -Be 1
            ((Get-OZOTestLogMessage) -join " ") | Should -Match "Process complete\."
        }
        It "regression: still exits with 1 when recording the unexpected error fails too (PaulBlart)" {
            Mock -CommandName Get-OZOUserInteractive -MockWith { throw "Injected unexpected failure" }
            # The fake logger also fails when the unexpected error is recorded
            $Logger = New-OZOTestLogger
            $Logger | Add-Member -MemberType ScriptMethod -Name Write -Force -Value {
                Param ([String]$Message, [String]$Level)
                If ($Message -like "Unexpected: *") { throw "Injected logger failure" }
                $this.Messages.Add([PSCustomObject]@{ Level = $Level; Message = $Message })
            }
            (Get-OZOTestState).Logger = $Logger
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation) 2>$null
            $Run.ExitCode | Should -Be 1
            ((Get-OZOTestLogMessage) -join " ") | Should -Match "Process complete\."
        }
        It "regression: sets exit code 1 and rethrows when an exception escapes the runner before any step (1.0.3)" {
            # The fake logger throws a .NET exception for the start message, which Run() writes before its own Try
            $Logger = New-OZOTestLogger
            $Logger | Add-Member -MemberType ScriptMethod -Name Write -Force -Value {
                Param ([String]$Message, [String]$Level)
                If ($Message -like "Process starting*") { throw [System.InvalidOperationException]::new("injected logger failure") }
                $this.Messages.Add([PSCustomObject]@{ Level = $Level; Message = $Message })
            }
            (Get-OZOTestState).Logger = $Logger
            $Parameters = New-OZOTestEnvironment -Mode Installation
            $Written = [System.Collections.Generic.List[Object]]::new()
            $global:LASTEXITCODE = -999
            { & $script:ScriptUnderTest @Parameters | ForEach-Object { $Written.Add($_) } } | Should -Throw "*injected logger failure*"
            $LASTEXITCODE | Should -Be 1
            # No step ran, so nothing was written
            $Written.Count | Should -Be 0
            Should -Invoke -CommandName Get-WindowsOptionalFeature -Times 0 -Exactly
        }
        It "regression: writes the results, sets exit code 1 and rethrows when an exception escapes the runner after the steps (1.0.3)" {
            # The fake logger throws a .NET exception for the closing message, which Run() writes after its own Try
            $Logger = New-OZOTestLogger
            $Logger | Add-Member -MemberType ScriptMethod -Name Write -Force -Value {
                Param ([String]$Message, [String]$Level)
                If ($Message -like "Process complete*") { throw [System.InvalidOperationException]::new("injected logger failure") }
                $this.Messages.Add([PSCustomObject]@{ Level = $Level; Message = $Message })
            }
            (Get-OZOTestState).Logger = $Logger
            $Parameters = New-OZOTestEnvironment -Mode Installation
            $Written = [System.Collections.Generic.List[Object]]::new()
            $global:LASTEXITCODE = -999
            { & $script:ScriptUnderTest @Parameters | ForEach-Object { $Written.Add($_) } } | Should -Throw "*injected logger failure*"
            $LASTEXITCODE | Should -Be 1
            # Every step ran, and its result was written before the error, so the operator sees what changed
            @($Written | ForEach-Object { $_.Step }) | Should -Be @("Environment", "Feature", "LocalGroup", "CustomISOs", "Network", "Summary")
        }
        It "regression: still exits with 1 when the results alone would give 3010 and only the closing message fails (D33, 1.0.3)" {
            # The fake logger throws for the closing message only; the feature needs a restart, so the results alone would give 3010
            $Logger = New-OZOTestLogger
            $Logger | Add-Member -MemberType ScriptMethod -Name Write -Force -Value {
                Param ([String]$Message, [String]$Level)
                If ($Message -like "Process complete*") { throw [System.InvalidOperationException]::new("injected logger failure") }
                $this.Messages.Add([PSCustomObject]@{ Level = $Level; Message = $Message })
            }
            (Get-OZOTestState).Logger = $Logger
            $Parameters = New-OZOTestEnvironment -Mode Installation
            (Get-OZOTestState).FeatureState = "EnablePending"
            $Written = [System.Collections.Generic.List[Object]]::new()
            $global:LASTEXITCODE = -999
            { & $script:ScriptUnderTest @Parameters | ForEach-Object { $Written.Add($_) } } | Should -Throw "*injected logger failure*"
            # D33: an escaped error means exit code 1, not the 3010 the results would give
            $LASTEXITCODE | Should -Be 1
            ($Written | Where-Object { $_.Step -eq "Feature" }).Status | Should -Be "RestartRequired"
        }
        It "regression: sets exit code 1, writes nothing and rethrows when an error stops the run before the runner exists (1.0.3)" {
            # Finding the script on the PATH comes before the runner is created
            Mock -CommandName Get-Command -ParameterFilter { $CommandType -eq "ExternalScript" } -MockWith { throw [System.InvalidOperationException]::new("injected main failure") }
            $Parameters = New-OZOTestEnvironment -Mode Installation
            $Written = [System.Collections.Generic.List[Object]]::new()
            $global:LASTEXITCODE = -999
            { & $script:ScriptUnderTest @Parameters | ForEach-Object { $Written.Add($_) } } | Should -Throw "*injected main failure*"
            $LASTEXITCODE | Should -Be 1
            $Written.Count | Should -Be 0
            Should -Invoke -CommandName New-OZOLogger -Times 0 -Exactly
        }
        It "regression: writes each result once when a command later in the pipeline fails (1.0.3)" {
            # The results are written after the Try, so the Catch can't catch a downstream error and write them again
            $Parameters = New-OZOTestEnvironment -Mode Installation
            $Seen = [System.Collections.Generic.List[Object]]::new()
            $global:LASTEXITCODE = -999
            { & $script:ScriptUnderTest @Parameters | ForEach-Object { $Seen.Add($_); If ($_.Step -eq "Summary") { throw "downstream failure" } } } | Should -Throw "*downstream failure*"
            @($Seen | ForEach-Object { $_.Step }) | Should -Be @("Environment", "Feature", "LocalGroup", "CustomISOs", "Network", "Summary")
            # The downstream error stopped the script before its exit, so the exit code is untouched
            $LASTEXITCODE | Should -Be -999
        }
        It "regression: sets exit code 1 and rethrows when New-OZOLogger returns nothing, a method call on null (1.0.3)" {
            # Run() calls Write on the logger before its own Try; on null that is a runtime error, not a .NET exception from the logger
            Mock -CommandName New-OZOLogger -MockWith { $null }
            $Parameters = New-OZOTestEnvironment -Mode Installation
            $global:LASTEXITCODE = -999
            { & $script:ScriptUnderTest @Parameters } | Should -Throw "*null-valued expression*"
            $LASTEXITCODE | Should -Be 1
            Should -Invoke -CommandName Get-WindowsOptionalFeature -Times 0 -Exactly
        }
    }

    Describe "Environment" {
        It "stops with exit code 1 in a session that isn't interactive" {
            (Get-OZOTestState).Interactive = $false
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Customization)
            $Run.Steps | Should -Be @("Environment", "Summary")
            (Get-Step $Run "Environment").Status | Should -Be "Failed"
            $Run.ExitCode | Should -Be 1
            Should -Invoke -CommandName Get-WindowsOptionalFeature -Times 0 -Exactly
        }
    }

    Describe "Hyper-V feature state" {
        It "handles <State> (enable restart needed: <RestartNeeded>) as <Expected>" -ForEach @(
            @{ State = "Enabled"; RestartNeeded = $true; Expected = "Satisfied"; Enables = 0; ExitCode = 0; Network = "Satisfied" }
            @{ State = "Disabled"; RestartNeeded = $true; Expected = "RestartRequired"; Enables = 1; ExitCode = 3010; Network = "Skipped" }
            @{ State = "Disabled"; RestartNeeded = $false; Expected = "Changed"; Enables = 1; ExitCode = 0; Network = "Satisfied" }
            @{ State = "DisabledWithPayloadRemoved"; RestartNeeded = $true; Expected = "RestartRequired"; Enables = 1; ExitCode = 3010; Network = "Skipped" }
            @{ State = "EnablePending"; RestartNeeded = $true; Expected = "RestartRequired"; Enables = 0; ExitCode = 3010; Network = "Skipped" }
            @{ State = "DisablePending"; RestartNeeded = $true; Expected = "Failed"; Enables = 0; ExitCode = 1; Network = "Skipped" }
            @{ State = "PartiallyInstalled"; RestartNeeded = $true; Expected = "RestartRequired"; Enables = 1; ExitCode = 3010; Network = "Skipped" }
            @{ State = "Superseded"; RestartNeeded = $true; Expected = "Failed"; Enables = 0; ExitCode = 1; Network = "Skipped" }
        ) {
            (Get-OZOTestState).FeatureState = $State
            (Get-OZOTestState).EnableRestartNeeded = $RestartNeeded
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            (Get-Step $Run "Feature").Status | Should -Be $Expected
            (Get-Step $Run "Network").Status | Should -Be $Network
            $Run.ExitCode | Should -Be $ExitCode
            Should -Invoke -CommandName Enable-WindowsOptionalFeature -Times $Enables -Exactly
        }
        It "enables the feature with -All and -NoRestart" {
            (Get-OZOTestState).FeatureState = "Disabled"
            $null = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            Should -Invoke -CommandName Enable-WindowsOptionalFeature -Times 1 -Exactly -ParameterFilter { $Online.IsPresent -and $All.IsPresent -and $NoRestart.IsPresent -and $FeatureName -eq "Microsoft-Hyper-V-All" }
        }
        It "regression: reports all satisfied when Hyper-V is Enabled and RestartRequired reads Possible (old scripts warned on every run)" {
            (Get-OZOTestState).FeatureState = "Enabled"
            (Get-OZOTestState).FeatureRestartField = "Possible"
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            (Get-Step $Run "Summary").Status | Should -Be "Satisfied"
            (Get-Step $Run "Network").Status | Should -Be "Satisfied"
            Should -Invoke -CommandName Get-OZOYesNo -Times 0 -Exactly
            $Run.ExitCode | Should -Be 0
        }
        It "fails without a strict-mode error when the feature doesn't exist on this edition" {
            (Get-OZOTestState).FeatureMissing = $true
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            (Get-Step $Run "Feature").Status | Should -Be "Failed"
            (Get-Step $Run "Feature").Message | Should -Be "The Microsoft-Hyper-V-All feature wasn't found on this edition of Windows. Hyper-V needs Windows 10 or 11 Pro, Enterprise or Education, or Windows Server."
            (Get-Step $Run "Network").Status | Should -Be "Skipped"
            Should -Invoke -CommandName Enable-WindowsOptionalFeature -Times 0 -Exactly
            $Run.ExitCode | Should -Be 1
        }
        It "fails when the feature can't be read" {
            Mock -CommandName Get-WindowsOptionalFeature -MockWith { Write-Error -Message "Injected feature failure" }
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            (Get-Step $Run "Feature").Message | Should -Match "Injected feature failure"
            $Run.ExitCode | Should -Be 1
        }
        It "tells the operator to restart first when enabling fails while Windows has a restart pending (<Pending>)" -ForEach @(
            @{ Pending = $true; Pattern = "restart first" }
            @{ Pending = $false; Pattern = "Enable it manually" }
        ) {
            (Get-OZOTestState).FeatureState = "Disabled"
            (Get-OZOTestState).PendingKey = $Pending
            Mock -CommandName Enable-WindowsOptionalFeature -MockWith { Write-Error -Message "0x800f082f" }
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            (Get-Step $Run "Feature").Message | Should -Match $Pattern
            $Run.ExitCode | Should -Be 1
        }
        It "declines to enable the feature with -WhatIf and skips the network" {
            (Get-OZOTestState).FeatureState = "Disabled"
            $Parameters = New-OZOTestEnvironment -Mode Installation
            $Parameters.WhatIf = $true
            $Run = Invoke-Run -Parameters $Parameters
            (Get-Step $Run "Feature").Status | Should -Be "Declined"
            (Get-Step $Run "Network").Status | Should -Be "Skipped"
            Should -Invoke -CommandName Enable-WindowsOptionalFeature -Times 0 -Exactly
            $Run.ExitCode | Should -Be 0
        }
    }

    Describe "Windows Server host (role path; mocked, untested on a real Server host)" {
        BeforeEach {
            (Get-OZOTestState).ProductType = 3
            $script:Parameters = New-OZOTestEnvironment -Mode Installation
        }
        It "regression: on ProductType <ProductType> uses the Hyper-V role and never the client feature, which returns nothing on Server" -ForEach @(@{ ProductType = 2 }, @{ ProductType = 3 }) {
            (Get-OZOTestState).ProductType = $ProductType
            (Get-OZOTestState).FeatureMissing = $true
            $Run = Invoke-Run -Parameters $script:Parameters
            Should -Invoke -CommandName Get-WindowsOptionalFeature -Times 0 -Exactly
            Should -Invoke -CommandName Enable-WindowsOptionalFeature -Times 0 -Exactly
            Should -Invoke -CommandName Install-WindowsFeature -Times 1 -Exactly -ParameterFilter { $Name -eq "Hyper-V" -and $IncludeManagementTools.IsPresent }
            (Get-Step $Run "Feature").Status | Should -Be "RestartRequired"
            (Get-Step $Run "Network").Status | Should -Be "Skipped"
            $Run.ExitCode | Should -Be 3010
        }
        It "handles the role state <State> as <Expected>" -ForEach @(
            @{ State = "Installed"; Expected = "Satisfied"; Installs = 0; ExitCode = 0; Network = "Satisfied" }
            @{ State = "InstallPending"; Expected = "RestartRequired"; Installs = 0; ExitCode = 3010; Network = "Skipped" }
            @{ State = "Available"; Expected = "RestartRequired"; Installs = 1; ExitCode = 3010; Network = "Skipped" }
            @{ State = "Removed"; Expected = "RestartRequired"; Installs = 1; ExitCode = 3010; Network = "Skipped" }
            @{ State = "Unknown"; Expected = "Failed"; Installs = 0; ExitCode = 1; Network = "Skipped" }
        ) {
            (Get-OZOTestState).ServerState = $State
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "Feature").Status | Should -Be $Expected
            (Get-Step $Run "Network").Status | Should -Be $Network
            $Run.ExitCode | Should -Be $ExitCode
            Should -Invoke -CommandName Install-WindowsFeature -Times $Installs -Exactly
        }
        It "reports Changed when the installation needs no restart" {
            (Get-OZOTestState).ServerRestartNeeded = "No"
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "Feature").Status | Should -Be "Changed"
        }
        It "fails when the installation reports no success" {
            (Get-OZOTestState).ServerSuccess = $false
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "Feature").Message | Should -Match "Unable to install the Hyper-V role \(exit code"
            $Run.ExitCode | Should -Be 1
        }
        It "fails when the installation throws" {
            # Stop explicitly: with RSAT installed, pwsh 7 loads ServerManager through the Windows PowerShell compatibility proxy, whose functions aren't advanced, so a mock of one takes -ErrorAction as an ordinary parameter
            Mock -CommandName Install-WindowsFeature -MockWith { Write-Error -Message "Injected install failure" -ErrorAction Stop }
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "Feature").Message | Should -Match "Injected install failure"
        }
        It "fails clearly when the role isn't found, ignoring other roles that match the name as a wildcard" {
            (Get-OZOTestState).ServerMissing = $true
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "Feature").Message | Should -Be "The Hyper-V role wasn't found on this edition of Windows Server."
            $Run.ExitCode | Should -Be 1
        }
        It "declines with -WhatIf" {
            $script:Parameters.WhatIf = $true
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "Feature").Status | Should -Be "Declined"
            Should -Invoke -CommandName Install-WindowsFeature -Times 0 -Exactly
        }
        It "uses an explicit -FeatureName on Server" {
            $script:Parameters.FeatureName = "Hyper-V-Custom"
            $null = Invoke-Run -Parameters $script:Parameters
            Should -Invoke -CommandName Get-WindowsFeature -Times 1 -Exactly -ParameterFilter { $Name -eq "Hyper-V-Custom" }
        }
        It "fails when the Windows edition can't be read" {
            Mock -CommandName Get-CimInstance -MockWith { Write-Error -Message "Injected OS failure" } -ParameterFilter { $ClassName -eq "Win32_OperatingSystem" }
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "Feature").Message | Should -Match "Unable to read the Windows edition"
        }
    }

    Describe "Restart" {
        BeforeEach {
            (Get-OZOTestState).FeatureState = "Disabled"
            (Get-OZOTestState).EnableRestartNeeded = $true
            $script:Parameters = New-OZOTestEnvironment -Mode Customization
        }
        It "restarts when the operator answers y" {
            (Get-OZOTestState).YesNo = "y"
            $Run = Invoke-Run -Parameters $script:Parameters
            Should -Invoke -CommandName Get-OZOYesNo -Times 1 -Exactly
            Should -Invoke -CommandName Restart-Computer -Times 1 -Exactly
            $Run.ExitCode | Should -Be 3010
        }
        It "doesn't restart when the operator answers n" {
            (Get-OZOTestState).YesNo = "n"
            $Run = Invoke-Run -Parameters $script:Parameters
            Should -Invoke -CommandName Restart-Computer -Times 0 -Exactly
            (Get-Step $Run "Summary").Status | Should -Be "RestartRequired"
            $Run.ExitCode | Should -Be 3010
        }
        It "neither asks nor restarts with -WhatIf" {
            (Get-OZOTestState).FeatureState = "EnablePending"
            (Get-OZOTestState).YesNo = "y"
            $script:Parameters.WhatIf = $true
            $null = Invoke-Run -Parameters $script:Parameters
            Should -Invoke -CommandName Get-OZOYesNo -Times 0 -Exactly
            Should -Invoke -CommandName Restart-Computer -Times 0 -Exactly
        }
        It "still asks and restarts with -Confirm:`$false" {
            (Get-OZOTestState).YesNo = "y"
            $script:Parameters.Confirm = $false
            $null = Invoke-Run -Parameters $script:Parameters
            Should -Invoke -CommandName Get-OZOYesNo -Times 1 -Exactly
            Should -Invoke -CommandName Restart-Computer -Times 1 -Exactly
        }
        It "doesn't restart, and still exits with 3010, when the session can't prompt" {
            Mock -CommandName Get-OZOYesNo -MockWith { throw "PowerShell is in NonInteractive mode. Read and Prompt functionality is not available." }
            $Run = Invoke-Run -Parameters $script:Parameters
            Should -Invoke -CommandName Restart-Computer -Times 0 -Exactly
            ((Get-OZOTestLogMessage -Level Information) -join " ") | Should -Match "Unable to ask about the restart"
            $Run.ExitCode | Should -Be 3010
        }
        It "neither asks nor restarts when PowerShell was started with -NonInteractive" {
            (Get-OZOTestState).CommandLineArgs = [String[]]@("pwsh.dll", "-NoProfile", "-NonInteractive", "-File", "script.ps1")
            (Get-OZOTestState).YesNo = "y"
            $Run = Invoke-Run -Parameters $script:Parameters
            Should -Invoke -CommandName Get-OZOYesNo -Times 0 -Exactly
            Should -Invoke -CommandName Restart-Computer -Times 0 -Exactly
            $Run.ExitCode | Should -Be 3010
        }
        It "logs an error and still exits with 3010 when the restart fails" {
            (Get-OZOTestState).YesNo = "y"
            Mock -CommandName Restart-Computer -MockWith { Write-Error -Message "Injected restart failure" }
            $Run = Invoke-Run -Parameters $script:Parameters
            ((Get-OZOTestLogMessage -Level Error) -join " ") | Should -Match "Injected restart failure"
            $Run.ExitCode | Should -Be 3010
        }
        It "downloads before the restart, but creates no switch, address or NAT" {
            (Get-OZOTestState).Switches.Clear()
            (Get-OZOTestState).Nats.Clear()
            $Run = Invoke-Run -Parameters $script:Parameters
            # One ADK installer, one release archive and four ISOs
            Should -Invoke -CommandName Save-OZODownload -Times 6 -Exactly
            Should -Invoke -CommandName Start-Process -Times 1 -Exactly
            ForEach ($Command in @("New-VMSwitch", "New-NetIPAddress", "New-NetNat", "Get-VMSwitch")) {
                Should -Invoke -CommandName $Command -Times 0 -Exactly
            }
            (Get-Step $Run "Network").Message | Should -Match "after the restart"
        }
        It "shows the rerun command in the summary and the warning" {
            $Run = Invoke-Run -Parameters $script:Parameters
            $Summary = (Get-Step $Run "Summary").Message
            $Summary | Should -Match ([Regex]::Escape("ozo-lab-implement-prerequisites.ps1' -Customization"))
            $Summary | Should -Match ([Regex]::Escape("-LabPath '" + $script:Parameters.LabPath + "'"))
            $Summary | Should -Match ([Regex]::Escape("-EvaluationISOs <the same hashtable as before> -LinuxISOs <the same hashtable as before>"))
            ((Get-OZOTestLogMessage -Level Warning) -join " ") | Should -Match "run this command again to finish"
        }
        It "exits with 1, not 3010, when a step also failed" {
            (Get-OZOTestState).FailDownloads.Add("https://adk.invalid/adksetup")
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "Summary").Status | Should -Be "Failed"
            (Get-Step $Run "Summary").Message | Should -Match "A restart is also needed"
            $Run.ExitCode | Should -Be 1
        }
        It "only warns when the Windows pending-restart keys are set" {
            (Get-OZOTestState).FeatureState = "Enabled"
            (Get-OZOTestState).PendingKey = $true
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            ((Get-OZOTestLogMessage -Level Warning) -join " ") | Should -Match "pending restart from other updates"
            (Get-Step $Run "Network").Status | Should -Be "Satisfied"
            Should -Invoke -CommandName Get-OZOYesNo -Times 0 -Exactly
            $Run.ExitCode | Should -Be 0
        }
        It "warns for the <Signal> signal from Get-OZOPendingReboot: <Warns> (1.0.1)" -ForEach @(
            @{ Signal = "Component Based Servicing"; Warns = $true }
            @{ Signal = "Windows Update"; Warns = $true }
            @{ Signal = "Computer rename"; Warns = $false }
        ) {
            (Get-OZOTestState).FeatureState = "Enabled"
            (Get-OZOTestState).PendingSignals = [String[]]@($Signal)
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            (((Get-OZOTestLogMessage -Level Warning) -join " ") -match "pending restart from other updates") | Should -Be $Warns
            Should -Invoke -CommandName Get-OZOPendingReboot -Times 1 -Exactly
            $Run.ExitCode | Should -Be 0
        }
        It "neither warns nor fails when the pending-restart check fails (1.0.1)" {
            (Get-OZOTestState).FeatureState = "Enabled"
            (Get-OZOTestState).PendingFails = $true
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            ((Get-OZOTestLogMessage -Level Warning) -join " ") | Should -Not -Match "pending restart from other updates"
            (Get-Step $Run "Summary").Status | Should -Be "Satisfied"
            $Run.ExitCode | Should -Be 0
        }
    }

    Describe "Local group" {
        It "is satisfied when the account is already a member, and doesn't add it" {
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            (Get-Step $Run "LocalGroup").Status | Should -Be "Satisfied"
            (Get-Step $Run "LocalGroup").Message | Should -Be ([Security.Principal.WindowsIdentity]::GetCurrent().Name + " is a member of Hyper-V Administrators.")
            Should -Invoke -CommandName Add-LocalGroupMember -Times 0 -Exactly
            Should -Invoke -CommandName Get-LocalGroup -Times 1 -Exactly -ParameterFilter { "$SID" -eq "S-1-5-32-578" }
        }
        It "adds the running account by SID, names it, and says it must sign out" {
            (Get-OZOTestState).GroupMembers.Clear()
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            (Get-Step $Run "LocalGroup").Status | Should -Be "Changed"
            $Name = [Security.Principal.WindowsIdentity]::GetCurrent().Name
            (Get-Step $Run "LocalGroup").Message | Should -Be ("Added " + $Name + " to Hyper-V Administrators. " + $Name + " must sign out and back in for it to take effect.")
            Should -Invoke -CommandName Add-LocalGroupMember -Times 1 -Exactly -ParameterFilter { "$Member" -eq (Get-OZOTestState).UserSid }
        }
        It "finds the group by name when -LocalGroup isn't a SID" {
            $Parameters = New-OZOTestEnvironment -Mode Installation
            $Parameters.LocalGroup = "Hyper-V Administrators"
            $null = Invoke-Run -Parameters $Parameters
            Should -Invoke -CommandName Get-LocalGroup -Times 1 -Exactly -ParameterFilter { $Name -eq "Hyper-V Administrators" }
        }
        It "treats 'already a member' as satisfied when the members can't be listed" {
            Mock -CommandName Get-LocalGroupMember -RemoveParameterType Group -MockWith { Write-Error -Message "Failed to compare two elements in the array." } -ParameterFilter { "$SID" -ne "S-1-5-32-544" }
            Mock -CommandName Add-LocalGroupMember -RemoveParameterType Group, Member -MockWith { Write-Error -Message "already a member" -ErrorId "MemberExists" }
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            (Get-Step $Run "LocalGroup").Status | Should -Be "Satisfied"
        }
        It "fails when the account can't be added, and names it" {
            (Get-OZOTestState).GroupMembers.Clear()
            Mock -CommandName Add-LocalGroupMember -RemoveParameterType Group, Member -MockWith { Write-Error -Message "Injected add failure" }
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            (Get-Step $Run "LocalGroup").Status | Should -Be "Failed"
            (Get-Step $Run "LocalGroup").Message | Should -Match ([Regex]::Escape("Unable to add " + [Security.Principal.WindowsIdentity]::GetCurrent().Name))
            $Run.ExitCode | Should -Be 1
        }
        It "fails when the group doesn't exist" {
            Mock -CommandName Get-LocalGroup -MockWith { Write-Error -Message "Injected group failure" }
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            (Get-Step $Run "LocalGroup").Message | Should -Match "Injected group failure"
        }
        It "declines to add the account with -WhatIf, and names it" {
            (Get-OZOTestState).GroupMembers.Clear()
            $Parameters = New-OZOTestEnvironment -Mode Installation
            $Parameters.WhatIf = $true
            $Run = Invoke-Run -Parameters $Parameters
            (Get-Step $Run "LocalGroup").Status | Should -Be "Declined"
            (Get-Step $Run "LocalGroup").Message | Should -Be ("Would add " + [Security.Principal.WindowsIdentity]::GetCurrent().Name + " to Hyper-V Administrators.")
            Should -Invoke -CommandName Add-LocalGroupMember -Times 0 -Exactly
        }
        It "skips the administrator check for the elevated account running the script, which is an administrator by definition" {
            (Get-OZOTestState).GroupMembers.Clear()
            (Get-OZOTestState).AdminMembers.Clear()
            (Get-OZOTestState).AdminMembers.Add([PSCustomObject]@{ Name = "CONTOSO\Domain Admins"; SID = "S-1-5-21-1-2-3-512"; ObjectClass = "Group" })
            $null = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            Should -Invoke -CommandName Get-LocalGroupMember -Times 0 -Exactly -ParameterFilter { "$SID" -eq "S-1-5-32-544" }
            ((Get-OZOTestLogMessage -Level Warning) -join " ") | Should -Not -Match "local administrator"
        }
        It "prints the removal command, built from the account, in the summary when the account <Case>" -ForEach @(
            @{ Case = "was added"; Clear = $true }
            @{ Case = "was already a member"; Clear = $false }
        ) {
            # Determine if the account starts outside the group
            If ($Clear -eq $true) { (Get-OZOTestState).GroupMembers.Clear() }
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            $Name = [Security.Principal.WindowsIdentity]::GetCurrent().Name
            $Expected = "To remove " + $Name + " from Hyper-V Administrators later, run from an elevated PowerShell: Remove-LocalGroupMember -SID S-1-5-32-578 -Member '" + $Name.Replace("'", "''") + "'"
            (Get-Step $Run "Summary").Message | Should -Match ([Regex]::Escape($Expected))
        }
        It "prints the removal command in a failed summary too" {
            (Get-OZOTestState).VmmsStatus = "Stopped"
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            (Get-Step $Run "Summary").Status | Should -Be "Failed"
            (Get-Step $Run "Summary").Message | Should -Match "Remove-LocalGroupMember -SID S-1-5-32-578"
        }
        It "doesn't print the removal command when the account isn't in the group" {
            (Get-OZOTestState).GroupMembers.Clear()
            Mock -CommandName Add-LocalGroupMember -RemoveParameterType Group, Member -MockWith { Write-Error -Message "Injected add failure" }
            $Run = Invoke-Run -Parameters (New-OZOTestEnvironment -Mode Installation)
            (Get-Step $Run "Summary").Message | Should -Not -Match "Remove-LocalGroupMember"
        }
    }

    Describe "Account to add (-Member and the desktop account)" {
        BeforeAll {
            # Use the built-in Administrator account (RID 500) as the other account; it exists on every Windows computer, even when disabled, so the real account lookup can be used
            $Current = [Security.Principal.WindowsIdentity]::GetCurrent()
            $script:CurrentName = $Current.Name
            $script:CurrentSid = $Current.User.Value
            $script:OtherSid = ($Current.User.AccountDomainSid.Value + "-500")
            # Determine if the running account is the built-in Administrator; use DefaultAccount (RID 503) then
            If ($script:OtherSid -eq $script:CurrentSid) { $script:OtherSid = ($Current.User.AccountDomainSid.Value + "-503") }
            $script:OtherName = (New-Object -TypeName Security.Principal.SecurityIdentifier -ArgumentList $script:OtherSid).Translate([Security.Principal.NTAccount]).Value
        }
        BeforeEach {
            $script:Parameters = New-OZOTestEnvironment -Mode Installation
            (Get-OZOTestState).GroupMembers.Clear()
        }
        Context "Desktop account detection (no -Member)" {
            It "doesn't ask when the desktop account is the running account" {
                $null = Invoke-Run -Parameters $script:Parameters
                Should -Invoke -CommandName Get-OZOYesNo -Times 0 -Exactly
                Should -Invoke -CommandName Add-LocalGroupMember -Times 1 -Exactly -ParameterFilter { "$Member" -eq $script:CurrentSid }
                Should -Invoke -CommandName Get-CimInstance -ModuleName OZO -Times 1 -Exactly -ParameterFilter { $ClassName -eq "Win32_Process" -and $Filter -eq ("Name='explorer.exe' AND SessionId=" + [Diagnostics.Process]::GetCurrentProcess().SessionId) }
            }
            It "adds the desktop account when the answer is y, and warns that it isn't an administrator" {
                (Get-OZOTestState).DesktopSid = $script:OtherSid
                (Get-OZOTestState).YesNo = "y"
                $Run = Invoke-Run -Parameters $script:Parameters
                Should -Invoke -CommandName Get-OZOYesNo -Times 1 -Exactly
                Should -Invoke -CommandName Add-LocalGroupMember -Times 1 -Exactly -ParameterFilter { "$Member" -eq $script:OtherSid }
                ((Get-OZOTestLogMessage -Level Information) -join " ") | Should -Match ([Regex]::Escape("Y adds " + $script:OtherName + ", so it can use Hyper-V without elevating; N adds " + $script:CurrentName + " instead. This gives the account you choose near-administrator access to this computer. Answer N if you keep a separate administrator account on purpose."))
                ((Get-OZOTestLogMessage -Level Warning) -join " ") | Should -Match ([Regex]::Escape($script:OtherName + " isn't a local administrator. Hyper-V Administrators membership is close to full administrator access to this computer: anything running as " + $script:OtherName + " can use Hyper-V to take control of it."))
                (Get-Step $Run "Summary").Message | Should -Match ([Regex]::Escape("To remove " + $script:OtherName + " from Hyper-V Administrators later"))
            }
            It "adds the running account when the answer is n, and says the desktop account must still elevate" {
                (Get-OZOTestState).DesktopSid = $script:OtherSid
                (Get-OZOTestState).YesNo = "n"
                $null = Invoke-Run -Parameters $script:Parameters
                Should -Invoke -CommandName Add-LocalGroupMember -Times 1 -Exactly -ParameterFilter { "$Member" -eq $script:CurrentSid }
                ((Get-OZOTestLogMessage -Level Information) -join " ") | Should -Match ([Regex]::Escape($script:OtherName + " will still need to elevate to use Hyper-V Manager and the lab scripts."))
                Get-OZOTestLogMessage -Level Warning | Should -BeNullOrEmpty
            }
            It "doesn't ask when the desktop account is already a member (the rerun after a restart)" {
                (Get-OZOTestState).DesktopSid = $script:OtherSid
                (Get-OZOTestState).GroupMembers.Add($script:OtherSid)
                $Run = Invoke-Run -Parameters $script:Parameters
                Should -Invoke -CommandName Get-OZOYesNo -Times 0 -Exactly
                Should -Invoke -CommandName Add-LocalGroupMember -Times 0 -Exactly
                (Get-Step $Run "LocalGroup").Message | Should -Be ($script:OtherName + " is a member of Hyper-V Administrators.")
            }
            It "doesn't ask again when the running account is already a member, but says how to add the desktop account" {
                (Get-OZOTestState).DesktopSid = $script:OtherSid
                (Get-OZOTestState).GroupMembers.Add($script:CurrentSid)
                $Run = Invoke-Run -Parameters $script:Parameters
                Should -Invoke -CommandName Get-OZOYesNo -Times 0 -Exactly
                (Get-Step $Run "LocalGroup").Status | Should -Be "Satisfied"
                ((Get-OZOTestLogMessage -Level Information) -join " ") | Should -Match ([Regex]::Escape("run again with -Member '" + $script:OtherName + "'"))
            }
            It "doesn't ask with -WhatIf, and names the -Member command" {
                (Get-OZOTestState).DesktopSid = $script:OtherSid
                $script:Parameters.WhatIf = $true
                $Run = Invoke-Run -Parameters $script:Parameters
                Should -Invoke -CommandName Get-OZOYesNo -Times 0 -Exactly
                (Get-Step $Run "LocalGroup").Status | Should -Be "Declined"
                (Get-Step $Run "LocalGroup").Message | Should -Be ("Would add " + $script:CurrentName + " to Hyper-V Administrators. Your desktop is signed in as " + $script:OtherName + "; to add that account instead, run again with -Member '" + $script:OtherName + "'.")
            }
            It "adds the running account without asking under -NonInteractive, and names the -Member command" {
                (Get-OZOTestState).DesktopSid = $script:OtherSid
                (Get-OZOTestState).CommandLineArgs = [String[]]@("powershell.exe", "-noni", "-File", "script.ps1")
                $null = Invoke-Run -Parameters $script:Parameters
                Should -Invoke -CommandName Get-OZOYesNo -Times 0 -Exactly
                Should -Invoke -CommandName Add-LocalGroupMember -Times 1 -Exactly -ParameterFilter { "$Member" -eq $script:CurrentSid }
                ((Get-OZOTestLogMessage -Level Information) -join " ") | Should -Match ([Regex]::Escape("Unable to ask which account to add, so adding " + $script:CurrentName + ". Your desktop is signed in as " + $script:OtherName + "; to add that account instead, run again with -Member '" + $script:OtherName + "'."))
            }
            It "adds the running account when the prompt fails, and names the -Member command" {
                (Get-OZOTestState).DesktopSid = $script:OtherSid
                Mock -CommandName Get-OZOYesNo -MockWith { throw "PowerShell is in NonInteractive mode. Read and Prompt functionality is not available." }
                $null = Invoke-Run -Parameters $script:Parameters
                Should -Invoke -CommandName Add-LocalGroupMember -Times 1 -Exactly -ParameterFilter { "$Member" -eq $script:CurrentSid }
                ((Get-OZOTestLogMessage -Level Information) -join " ") | Should -Match ([Regex]::Escape("Unable to ask which account to add, so adding " + $script:CurrentName))
            }
            It "uses the running account without asking when <Case>" -ForEach @(
                @{ Case = "explorer.exe isn't running in this session"; Setup = { (Get-OZOTestState).ExplorerMissing = $true } }
                @{ Case = "the owner can't be read"; Setup = { (Get-OZOTestState).OwnerReturnValue = 2 } }
                @{ Case = "the process lookup fails"; Setup = { Mock -CommandName Get-CimInstance -ModuleName OZO -MockWith { throw "Injected CIM failure" } -ParameterFilter { $ClassName -eq "Win32_Process" } } }
            ) {
                (Get-OZOTestState).DesktopSid = $script:OtherSid
                . $Setup
                $null = Invoke-Run -Parameters $script:Parameters
                Should -Invoke -CommandName Get-OZOYesNo -Times 0 -Exactly
                Should -Invoke -CommandName Add-LocalGroupMember -Times 1 -Exactly -ParameterFilter { "$Member" -eq $script:CurrentSid }
            }
        }
        Context "Desktop account identification (PaulBlart F3)" {
            BeforeEach {
                $script:ExplorerPath = Join-Path -Path $Env:SystemRoot -ChildPath "explorer.exe"
            }
            It "regression: refuses before any step when File Explorer runs as two accounts in the session, naming both" {
                (Get-OZOTestState).Explorers = @(
                    [PSCustomObject]@{ Name = "explorer.exe"; ExecutablePath = $script:ExplorerPath; OwnerSid = $script:CurrentSid }
                    [PSCustomObject]@{ Name = "explorer.exe"; ExecutablePath = $script:ExplorerPath; OwnerSid = $script:OtherSid }
                )
                $Run = Invoke-Run -Parameters $script:Parameters
                $Run.Steps | Should -Be @("Environment", "Summary")
                (Get-Step $Run "Environment").Status | Should -Be "Failed"
                (Get-Step $Run "Environment").Message | Should -Match ([Regex]::Escape("File Explorer runs as more than one account in this session (" + $script:CurrentName + " (" + $script:CurrentSid + ") and " + $script:OtherName + " (" + $script:OtherSid + "))"))
                Should -Invoke -CommandName Add-LocalGroupMember -Times 0 -Exactly
                $Run.ExitCode | Should -Be 1
            }
            It "uses the one account when several File Explorer processes belong to it" {
                (Get-OZOTestState).Explorers = @(
                    [PSCustomObject]@{ Name = "explorer.exe"; ExecutablePath = $script:ExplorerPath; OwnerSid = $script:OtherSid }
                    [PSCustomObject]@{ Name = "explorer.exe"; ExecutablePath = $script:ExplorerPath.ToUpperInvariant(); OwnerSid = $script:OtherSid }
                )
                (Get-OZOTestState).YesNo = "y"
                $null = Invoke-Run -Parameters $script:Parameters
                Should -Invoke -CommandName Add-LocalGroupMember -Times 1 -Exactly -ParameterFilter { "$Member" -eq $script:OtherSid }
            }
            It "regression: ignores an explorer.exe that <Case>" -ForEach @(
                @{ Case = "isn't Windows' own"; ExePath = "C:\Users\Public\explorer.exe" }
                @{ Case = "doesn't report its path"; ExePath = $null }
            ) {
                (Get-OZOTestState).Explorers = @([PSCustomObject]@{ Name = "explorer.exe"; ExecutablePath = $ExePath; OwnerSid = $script:OtherSid })
                $null = Invoke-Run -Parameters $script:Parameters
                Should -Invoke -CommandName Invoke-CimMethod -ModuleName OZO -Times 0 -Exactly -ParameterFilter { $MethodName -eq "GetOwnerSid" }
                Should -Invoke -CommandName Get-OZOYesNo -Times 0 -Exactly
                Should -Invoke -CommandName Add-LocalGroupMember -Times 1 -Exactly -ParameterFilter { "$Member" -eq $script:CurrentSid }
            }
            It "regression: treats an owner that isn't a well-formed SID as unknown" {
                (Get-OZOTestState).DesktopSid = "S-1-5-21-1' OR 1=1"
                $null = Invoke-Run -Parameters $script:Parameters
                Should -Invoke -CommandName Get-OZOYesNo -Times 0 -Exactly
                Should -Invoke -CommandName Add-LocalGroupMember -Times 1 -Exactly -ParameterFilter { "$Member" -eq $script:CurrentSid }
            }
        }
        Context "-Member" {
            It "adds the account given as <Form>, without looking for a desktop account" -ForEach @(
                @{ Form = "COMPUTER\user"; Value = { $script:OtherName }; Alias = $false }
                @{ Form = ".\user"; Value = { ".\" + $script:OtherName.Split("\")[1] }; Alias = $false }
                @{ Form = "a SID, through the -Account alias"; Value = { $script:OtherSid }; Alias = $true }
            ) {
                # Determine if the alias is used
                If ($Alias -eq $true) { $script:Parameters.Account = (& $Value) } Else { $script:Parameters.Member = (& $Value) }
                (Get-OZOTestState).DesktopSid = "S-1-5-21-9-9-9-1001"
                $Run = Invoke-Run -Parameters $script:Parameters
                Should -Invoke -CommandName Add-LocalGroupMember -Times 1 -Exactly -ParameterFilter { "$Member" -eq $script:OtherSid }
                Should -Invoke -CommandName Get-CimInstance -ModuleName OZO -Times 0 -Exactly -ParameterFilter { $ClassName -eq "Win32_Process" }
                Should -Invoke -CommandName Get-OZOYesNo -Times 0 -Exactly
                (Get-Step $Run "LocalGroup").Message | Should -Match ([Regex]::Escape("Added " + $script:OtherName + " to Hyper-V Administrators. " + $script:OtherName + " must sign out and back in"))
            }
            It "fails before any step for an account that doesn't exist" {
                $script:Parameters.Member = "NoSuchUser-" + [Guid]::NewGuid().Guid.Substring(0, 8)
                $Run = Invoke-Run -Parameters $script:Parameters
                $Run.Steps | Should -Be @("Environment", "Summary")
                (Get-Step $Run "Environment").Message | Should -Be ("Unable to find the account '" + $script:Parameters.Member + "'. Use DOMAIN\user, COMPUTER\user or a SID.")
                $Run.ExitCode | Should -Be 1
                Should -Invoke -CommandName Get-WindowsOptionalFeature -Times 0 -Exactly
            }
            It "refuses <Value> before any step" -ForEach @(
                @{ Value = "Everyone" }
                @{ Value = "S-1-1-0" }
                @{ Value = "NT AUTHORITY\Authenticated Users" }
                @{ Value = "BUILTIN\Users" }
                @{ Value = "S-1-5-21-1-2-3-513" }
                @{ Value = "S-1-5-21-1-2-3-515" }
                @{ Value = "S-1-5-21-1-2-3-501" }
                @{ Value = "S-1-5-21-1-2-3-514" }
            ) {
                $script:Parameters.Member = $Value
                $Run = Invoke-Run -Parameters $script:Parameters
                (Get-Step $Run "Environment").Message | Should -Match "isn't a single user account"
                $Run.ExitCode | Should -Be 1
                Should -Invoke -CommandName Add-LocalGroupMember -Times 0 -Exactly
                Should -Invoke -CommandName Get-WindowsOptionalFeature -Times 0 -Exactly
            }
            It "regression: refuses a local group given as a SID, before any step (PaulBlart D7)" {
                $GroupSid = (New-Object -TypeName Security.Principal.SecurityIdentifier -ArgumentList $script:OtherSid).AccountDomainSid.Value + "-1099"
                (Get-OZOTestState).LocalGroupSids.Add($GroupSid)
                $script:Parameters.Member = $GroupSid
                $Run = Invoke-Run -Parameters $script:Parameters
                (Get-Step $Run "Environment").Message | Should -Match "is a local group, not a user account"
                $Run.ExitCode | Should -Be 1
                Should -Invoke -CommandName Get-WindowsOptionalFeature -Times 0 -Exactly
            }
            It "skips the administrator check when -Member names the running account" {
                $script:Parameters.Member = $script:CurrentName
                $null = Invoke-Run -Parameters $script:Parameters
                Should -Invoke -CommandName Get-LocalGroupMember -Times 0 -Exactly -ParameterFilter { "$SID" -eq "S-1-5-32-544" }
            }
            It "doesn't warn when the account is a local administrator" {
                $script:Parameters.Member = $script:OtherName
                (Get-OZOTestState).AdminMembers.Add([PSCustomObject]@{ Name = $script:OtherName; SID = $script:OtherSid; ObjectClass = "User" })
                $null = Invoke-Run -Parameters $script:Parameters
                Should -Invoke -CommandName Get-LocalGroupMember -Times 1 -Exactly -ParameterFilter { "$SID" -eq "S-1-5-32-544" }
                Get-OZOTestLogMessage -Level Warning | Should -BeNullOrEmpty
            }
            It "says it can't tell, rather than guessing, when <Case>" -ForEach @(
                @{ Case = "the Administrators group can't be listed"; Fails = $true; Pattern = "can't be listed" }
                @{ Case = "a group in Administrators may contain the account"; Fails = $false; Pattern = "may be a member through CONTOSO\\Domain Admins" }
            ) {
                $script:Parameters.Member = $script:OtherName
                (Get-OZOTestState).AdminListFails = $Fails
                (Get-OZOTestState).AdminMembers.Clear()
                (Get-OZOTestState).AdminMembers.Add([PSCustomObject]@{ Name = "CONTOSO\Domain Admins"; SID = "S-1-5-21-1-2-3-512"; ObjectClass = "Group" })
                $null = Invoke-Run -Parameters $script:Parameters
                $Warnings = (Get-OZOTestLogMessage -Level Warning) -join " "
                $Warnings | Should -Match ([Regex]::Escape("Unable to determine whether " + $script:OtherName + " is a local administrator"))
                $Warnings | Should -Match $Pattern
            }
            It "repeats -Member in the rerun command, quoted" {
                (Get-OZOTestState).FeatureState = "Disabled"
                $script:Parameters.Member = $script:OtherName
                $Run = Invoke-Run -Parameters $script:Parameters
                (Get-Step $Run "Summary").Message | Should -Match ([Regex]::Escape("-Member '" + $script:OtherName + "'"))
            }
        }
    }

    Describe "Windows ADK" {
        BeforeEach {
            $script:Parameters = New-OZOTestEnvironment -Mode Customization
        }
        It "is satisfied and downloads nothing when both tools exist" {
            ForEach ($Tool in @($script:Parameters.OscdimgExePath, $script:Parameters.SimExePath)) { $null = New-Item -ItemType File -Path $Tool -Force }
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "ADK").Status | Should -Be "Satisfied"
            Should -Invoke -CommandName Save-OZODownload -Times 0 -Exactly -ParameterFilter { $Uri -eq "https://adk.invalid/adksetup" }
            Should -Invoke -CommandName Start-Process -Times 0 -Exactly
        }
        It "downloads into a new admin-only temporary folder, verifies, installs the Deployment Tools and removes the folder" {
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "ADK").Status | Should -Be "Changed"
            Should -Invoke -CommandName Save-OZODownload -Times 1 -Exactly -ParameterFilter { $Uri -eq "https://adk.invalid/adksetup" -and $OutFile -like ((Get-OZOTestState).Temp + "\ozo-lab-*\adksetup.exe.partial") }
            $Created = @((Get-OZOTestState).NewDirectories | Where-Object { $_.Path -like ((Get-OZOTestState).Temp + "\ozo-lab-*") })
            $Created.Count | Should -Be 1
            $Created[0].AdminOnly | Should -BeTrue
            $Created[0].Owner | Should -Be "S-1-5-32-544"
            Should -Invoke -CommandName Set-Acl -Times 0 -Exactly -ParameterFilter { $LiteralPath -like ((Get-OZOTestState).Temp + "\ozo-lab-*") }
            Should -Invoke -CommandName Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -like "*\ozo-lab-*\adksetup.exe" -and ($ArgumentList -join " ") -eq "/quiet /norestart /features OptionId.DeploymentTools" -and $PassThru.IsPresent }
            @(Get-ChildItem -LiteralPath (Get-OZOTestState).Temp).Count | Should -Be 0
        }
        It "refuses and never runs an installer when <Case> (PaulBlart M1)" -ForEach @(
            @{ Case = "it is the Windows Driver Kit"; Property = "AdkProduct"; Value = "Windows Driver Kit - Windows 10.0.19041.685"; Pattern = "Windows Driver Kit" }
            @{ Case = "the signature isn't valid"; Property = "SignatureStatus"; Value = "HashMismatch"; Pattern = "HashMismatch" }
            @{ Case = "it isn't signed"; Property = "SignatureStatus"; Value = "NotSigned"; Pattern = "NotSigned" }
            @{ Case = "the signer isn't Microsoft"; Property = "SignerSubject"; Value = "CN=Contoso, O=Contoso, C=US"; Pattern = "not Microsoft Corporation" }
            @{ Case = "the issuer isn't Microsoft"; Property = "SignerIssuer"; Value = "CN=Evil CA, O=Evil, C=US"; Pattern = "not Microsoft Corporation" }
        ) {
            (Get-OZOTestState).$Property = $Value
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "ADK").Status | Should -Be "Failed"
            (Get-Step $Run "ADK").Message | Should -Match "Refused to run"
            (Get-Step $Run "ADK").Message | Should -Match $Pattern
            Should -Invoke -CommandName Start-Process -Times 0 -Exactly
            $Run.ExitCode | Should -Be 1
        }
        It "names the signer and the issuer when it refuses the signature (Test-OZOMicrosoftSignature, 1.0.1)" {
            (Get-OZOTestState).SignerIssuer = "CN=Evil CA, O=Evil, C=US"
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "ADK").Message | Should -Match ([Regex]::Escape("Refused to run the downloaded installer: it is signed by 'CN=Microsoft Corporation, O=Microsoft Corporation, L=Redmond, S=Washington, C=US', issued by 'CN=Evil CA, O=Evil, C=US', not Microsoft Corporation."))
            Should -Invoke -CommandName Start-Process -Times 0 -Exactly
        }
        It "security: refuses a signer whose quoted name only looks like Microsoft Corporation, which 1.0.0 accepted (1.0.1)" {
            (Get-OZOTestState).SignerSubject = 'CN=Microsoft Corporation, OU="a, O=Microsoft Corporation, b", O=Contoso, C=US'
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "ADK").Status | Should -Be "Failed"
            (Get-Step $Run "ADK").Message | Should -Match "Refused to run the downloaded installer: it is signed by "
            Should -Invoke -CommandName Start-Process -Times 0 -Exactly
            $Run.ExitCode | Should -Be 1
        }
        It "refuses, as a refusal rather than an unexpected error, a signature that can't be read (1.0.1)" {
            Mock -CommandName Get-AuthenticodeSignature -ModuleName OZO -MockWith { throw "Injected signature failure" }
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "ADK").Status | Should -Be "Failed"
            (Get-Step $Run "ADK").Message | Should -Match ([Regex]::Escape("Refused to run the downloaded installer: its Authenticode signature can't be read (Injected signature failure)."))
            Should -Invoke -CommandName Start-Process -Times 0 -Exactly
        }
        It "regression: stops the installer and fails after the deadline instead of waiting forever" {
            (Get-OZOTestState).AdkFinishes = $false
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "ADK").Message | Should -Match "did not finish within 30 minutes"
            (Get-OZOTestState).AdkKilled | Should -BeTrue
        }
        It "fails on installer exit code 1603" {
            (Get-OZOTestState).AdkExitCode = 1603
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "ADK").Message | Should -Match "exit code 1603"
        }
        It "fails on a negative installer exit code, as an HRESULT reads" {
            (Get-OZOTestState).AdkExitCode = -2147023294
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "ADK").Status | Should -Be "Failed"
            (Get-Step $Run "ADK").Message | Should -Match "failed with exit code -2147023294"
        }
        It "reports a restart when the installer exits with 3010" {
            (Get-OZOTestState).AdkExitCode = 3010
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "ADK").Status | Should -Be "RestartRequired"
            $Run.ExitCode | Should -Be 3010
        }
        It "fails when the installer exits with 0 but the tools are missing" {
            (Get-OZOTestState).AdkCreatesTools = $false
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "ADK").Message | Should -Match "is missing"
        }
        It "regression: says download, not install, when the download fails, and leaves no partial file" {
            (Get-OZOTestState).FailDownloads.Add("https://adk.invalid/adksetup")
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "ADK").Message | Should -Match "Unable to download or install"
            Should -Invoke -CommandName Start-Process -Times 0 -Exactly
            @(Get-ChildItem -LiteralPath (Get-OZOTestState).Temp -Recurse -Filter "*.partial").Count | Should -Be 0
        }
        It "regression: downloads, checks and runs the installer in the temporary folder, and only saves a copy at -WinAdkPath (D15)" {
            $script:Parameters.WinAdkPath = Join-Path -Path (Get-OZOTestState).Root -ChildPath "adksetup.exe"
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "ADK").Status | Should -Be "Changed"
            Should -Invoke -CommandName Save-OZODownload -Times 1 -Exactly -ParameterFilter { $Uri -eq "https://adk.invalid/adksetup" -and $OutFile -like ((Get-OZOTestState).Temp + "\ozo-lab-*\adksetup.exe.partial") }
            Should -Invoke -CommandName Get-AuthenticodeSignature -ModuleName OZO -Times 1 -Exactly -ParameterFilter { "$LiteralPath" -like ((Get-OZOTestState).Temp + "\ozo-lab-*\adksetup.exe") }
            Should -Invoke -CommandName Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -like ((Get-OZOTestState).Temp + "\ozo-lab-*\adksetup.exe") }
            Should -Invoke -CommandName Start-Process -Times 0 -Exactly -ParameterFilter { $FilePath -eq $script:Parameters.WinAdkPath }
            Get-Content -LiteralPath $script:Parameters.WinAdkPath -Raw | Should -Be "https://adk.invalid/adksetup"
            ((Get-OZOTestLogMessage -Level Information) -join " ") | Should -Match ([Regex]::Escape("Saved a copy of the Windows ADK installer at '" + $script:Parameters.WinAdkPath + "'"))
        }
        It "doesn't save a copy at -WinAdkPath of an installer it refused (D15)" {
            $script:Parameters.WinAdkPath = Join-Path -Path (Get-OZOTestState).Root -ChildPath "adksetup.exe"
            (Get-OZOTestState).SignatureStatus = "NotSigned"
            $null = Invoke-Run -Parameters $script:Parameters
            Test-Path -LiteralPath $script:Parameters.WinAdkPath | Should -BeFalse
        }
        It "only warns when the copy at -WinAdkPath can't be saved, because the installation already worked (D15)" {
            $script:Parameters.WinAdkPath = Join-Path -Path (Get-OZOTestState).Root -ChildPath "a-folder"
            $null = New-Item -ItemType Directory -Path $script:Parameters.WinAdkPath
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "ADK").Status | Should -Be "Changed"
            ((Get-OZOTestLogMessage -Level Warning) -join " ") | Should -Match "Unable to save a copy of the Windows ADK installer"
            @(Get-ChildItem -LiteralPath $script:Parameters.WinAdkPath -Force).Count | Should -Be 0
        }
        It "regression: replaces a hard link planted at -WinAdkPath without changing the file it leads to (PaulBlart F1)" {
            $Victim = Join-Path -Path (Get-OZOTestState).Root -ChildPath "victim.txt"
            [System.IO.File]::WriteAllText($Victim, "victim")
            $script:Parameters.WinAdkPath = Join-Path -Path (Get-OZOTestState).Root -ChildPath "adksetup.exe"
            $null = New-Item -ItemType HardLink -Path $script:Parameters.WinAdkPath -Value $Victim
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "ADK").Status | Should -Be "Changed"
            [System.IO.File]::ReadAllText($Victim) | Should -Be "victim"
            [System.IO.File]::ReadAllText($script:Parameters.WinAdkPath) | Should -Be "https://adk.invalid/adksetup"
        }
        It "regression: refuses a -WinAdkPath below a junction, and writes nothing where it leads (PaulBlart F1)" {
            $Elsewhere = Join-Path -Path (Get-OZOTestState).Root -ChildPath "Elsewhere"
            $Link = Join-Path -Path (Get-OZOTestState).Root -ChildPath "Link"
            $null = New-Item -ItemType Directory -Path $Elsewhere
            $null = New-Item -ItemType Junction -Path $Link -Value $Elsewhere
            $script:Parameters.WinAdkPath = Join-Path -Path $Link -ChildPath "adksetup.exe"
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "ADK").Status | Should -Be "Changed"
            ((Get-OZOTestLogMessage -Level Warning) -join " ") | Should -Match ([Regex]::Escape("Unable to save a copy of the Windows ADK installer at '" + $script:Parameters.WinAdkPath + "' ('" + $Link + "' is a junction or symbolic link"))
            @(Get-ChildItem -LiteralPath $Elsewhere -Force).Count | Should -Be 0
            [System.IO.Directory]::Delete($Link)
        }
        It "regression: doesn't replace a file that appears at -WinAdkPath while the copy is prepared, and only warns (PaulBlart F1)" {
            $script:Parameters.WinAdkPath = Join-Path -Path (Get-OZOTestState).Root -ChildPath "adksetup.exe"
            # The file appears between the checks and the move: while the copy's permissions are set in the temporary folder
            Mock -CommandName Set-Acl -RemoveParameterType AclObject -ParameterFilter { "$LiteralPath" -like "*\copy-*.partial" } -MockWith { [System.IO.File]::WriteAllText((Join-Path -Path (Get-OZOTestState).Root -ChildPath "adksetup.exe"), "planted") }
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "ADK").Status | Should -Be "Changed"
            [System.IO.File]::ReadAllText($script:Parameters.WinAdkPath) | Should -Be "planted"
            ((Get-OZOTestLogMessage -Level Warning) -join " ") | Should -Match ([Regex]::Escape("Unable to save a copy of the Windows ADK installer at '" + $script:Parameters.WinAdkPath + "'"))
        }
        It "regression: gives the copy its permissions in the temporary folder, never at -WinAdkPath (PaulBlart F1)" {
            $script:Parameters.WinAdkPath = Join-Path -Path (Get-OZOTestState).Root -ChildPath "adksetup.exe"
            $null = Invoke-Run -Parameters $script:Parameters
            Should -Invoke -CommandName Set-Acl -Times 1 -Exactly -ParameterFilter { "$LiteralPath" -like ((Get-OZOTestState).Temp + "\ozo-lab-*\copy-*.partial") -and $AclObject.AreAccessRulesProtected -eq $true -and ((@($AclObject.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]) | ForEach-Object { $_.IdentityReference.Value }) | Sort-Object) -join ",") -eq ((@([Security.Principal.WindowsIdentity]::GetCurrent().User.Value, "S-1-5-18", "S-1-5-32-544") | Sort-Object) -join ",") }
            Should -Invoke -CommandName Set-Acl -Times 0 -Exactly -ParameterFilter { "$LiteralPath" -eq $script:Parameters.WinAdkPath }
        }
    }

    Describe "OZO Lab release" {
        BeforeEach {
            $script:Parameters = New-OZOTestEnvironment -Mode Customization
            $script:LabPath = $script:Parameters.LabPath
        }
        It "downloads the pinned release, extracts it with ISO and Mount folders, and removes the staging and temporary folders" {
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Changed"
            Should -Invoke -CommandName Invoke-RestMethod -Times 1 -Exactly -ParameterFilter { $Uri -eq $script:Parameters.LabReleaseUri }
            ForEach ($Item in @("Builds\Windows Client\OZO AD Lab", "Builds\Windows Server\OZO AD Lab", "WIM\Windows Client", "WIM\Windows Server", "ISO", "Mount", "README.md")) {
                Test-Path -LiteralPath (Join-Path -Path $script:LabPath -ChildPath $Item) | Should -BeTrue -Because $Item
            }
            @(Get-ChildItem -LiteralPath (Get-OZOTestState).Root -Filter "*.partial").Count | Should -Be 0
            @(Get-ChildItem -LiteralPath (Get-OZOTestState).Temp).Count | Should -Be 0
        }
        It "regression: creates the staging folder with its admin-only ACL in one step, before copying into it (PaulBlart L2, step 4 D)" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Created = @((Get-OZOTestState).NewDirectories | Where-Object { $_.Path -like ($script:LabPath + ".*.partial") })
            $Created.Count | Should -Be 1
            $Created[0].AdminOnly | Should -BeTrue
            $Created[0].Owner | Should -Be "S-1-5-32-544"
            # Twice: when Administrators becomes the owner of everything in it, and when the operator's read access is added (D20); the old script also restricted it with Set-Acl after creating it
            Should -Invoke -CommandName Set-Acl -Times 2 -Exactly -ParameterFilter { $LiteralPath -like ($script:LabPath + ".*.partial") }
        }
        It "creates only the staging folder with any missing parent folders, and the temporary folder and Mount in folders that exist (1.0.1)" {
            $null = Invoke-Run -Parameters $script:Parameters
            @((Get-OZOTestState).NewDirectories | Where-Object { $_.Path -like ($script:LabPath + ".*.partial") -and $_.CreateParents -eq $true }).Count | Should -Be 1
            @((Get-OZOTestState).NewDirectories | Where-Object { $_.Path -notlike ($script:LabPath + ".*.partial") -and $_.CreateParents -eq $true }).Count | Should -Be 0
            @((Get-OZOTestState).NewDirectories | Where-Object { $_.Path -like ($script:LabPath + ".*.partial\Mount") }).Count | Should -Be 1
        }
        It "creates the missing parent folders of a -LabPath, as 1.0.0 did" {
            $script:Parameters.LabPath = Join-Path -Path (Get-OZOTestState).Root -ChildPath "new\labs\ozo-lab"
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Changed"
            Test-Path -LiteralPath (Join-Path -Path $script:Parameters.LabPath -ChildPath "Builds\Windows Client") -PathType Container | Should -BeTrue
        }
        It "security: refuses to create the lab folder through a junction among its parent folders (New-OZODirectoryWithSecurity, 1.0.1)" {
            $Target = Join-Path -Path (Get-OZOTestState).Root -ChildPath "elsewhere"
            $null = New-Item -ItemType Directory -Path $Target
            $Link = Join-Path -Path (Get-OZOTestState).Root -ChildPath "linked"
            $null = New-Item -ItemType Junction -Path $Link -Target $Target
            Try {
                $script:Parameters.LabPath = Join-Path -Path $Link -ChildPath "ozo-lab"
                $Run = Invoke-Run -Parameters $script:Parameters
                (Get-Step $Run "LabResources").Status | Should -Be "Failed"
                @(Get-ChildItem -LiteralPath $Target -Force).Count | Should -Be 0
                $Run.ExitCode | Should -Be 1
            } Finally {
                [System.IO.Directory]::Delete($Link)
            }
        }
        It "security: refuses a junction above -LabPath <Where> before downloading, naming the link and suggesting a drive letter (PaulBlart L1)" -ForEach @(
            @{ Where = "as its parent"; Child = "ozo-lab" }
            @{ Where = "above missing parent folders"; Child = "new\labs\ozo-lab" }
        ) {
            $Target = Join-Path -Path (Get-OZOTestState).Root -ChildPath "elsewhere"
            $null = New-Item -ItemType Directory -Path $Target
            $Link = Join-Path -Path (Get-OZOTestState).Root -ChildPath "linked"
            $null = New-Item -ItemType Junction -Path $Link -Target $Target
            Try {
                $script:Parameters.LabPath = Join-Path -Path $Link -ChildPath $Child
                $Run = Invoke-Run -Parameters $script:Parameters
                (Get-Step $Run "LabResources").Status | Should -Be "Failed"
                (Get-Step $Run "LabResources").Message | Should -BeLike ("Refusing to create the lab folder '" + $script:Parameters.LabPath + "' through a link: '" + $Link + "' is a junction, symbolic link or mounted folder. *Choose a -LabPath on a drive letter with no links*")
                (Get-Step $Run "LabResources").Message | Should -Not -Match "internet connection"
                Should -Invoke -CommandName Invoke-RestMethod -Times 0 -Exactly
                Should -Invoke -CommandName Save-OZODownload -Times 0 -Exactly -ParameterFilter { $OutFile -like "*ozo-lab.zip" }
                @(Get-ChildItem -LiteralPath $Target -Force).Count | Should -Be 0
                $Run.ExitCode | Should -Be 1
            } Finally {
                [System.IO.Directory]::Delete($Link)
            }
        }
        It "refuses -LabPath before downloading when the folders above it can't be checked for links (PaulBlart L1)" {
            Mock -CommandName Get-OZOReparsePoint -MockWith { throw "Injected access denied" }
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -BeLike "Refusing to create the lab folder '*': unable to check the folders above it for junctions, symbolic links and mounted folders (Injected access denied).*"
            Should -Invoke -CommandName Invoke-RestMethod -Times 0 -Exactly
            Test-Path -LiteralPath $script:LabPath | Should -BeFalse
        }
        It "gives the link advice, not the internet advice, when a link appears above the staging folder during the download (PaulBlart L1)" {
            # Keep the real function, so the mock can pass every other folder to it; a module-qualified name would reach the mock again
            $Real = Get-Command -Name New-OZODirectoryWithSecurity -Module OZOFiles -CommandType Function
            Mock -CommandName New-OZODirectoryWithSecurity -MockWith { If ($LiteralPath -notlike "*.partial") { return (& $Real -LiteralPath $LiteralPath -Security $Security -CreateParents:$CreateParents -Confirm:$false -ErrorAction Stop) }; throw (New-Object -TypeName System.Management.Automation.ErrorRecord -ArgumentList (New-Object -TypeName System.UnauthorizedAccessException -ArgumentList "'C:\injected' became a junction, symbolic link or other reparse point while 'x' was being created."), "OZOFilesDirectoryLinked", ([System.Management.Automation.ErrorCategory]::SecurityError), "x") }
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -BeLike "Refusing to create the lab folder '*' through a link: 'C:\injected' became a junction*Choose a -LabPath on a drive letter with no links*"
            Should -Invoke -CommandName New-OZODirectoryWithSecurity -Times 1 -Exactly -ParameterFilter { $LiteralPath -like "*.partial" }
            (Get-Step $Run "LabResources").Message | Should -Not -Match "internet connection"
            Test-Path -LiteralPath $script:LabPath | Should -BeFalse
        }
        It "gives the link advice, not 'remove the lab folder', when creating Mount in an existing lab folder is refused for a link (PaulBlart L1)" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Mount = Join-Path -Path $script:LabPath -ChildPath "Mount"
            Remove-Item -LiteralPath $Mount
            # Keep the real function, so the mock can pass every other folder to it; a module-qualified name would reach the mock again
            $OZOTestRealNewDirectory = Get-Command -Name New-OZODirectoryWithSecurity -Module OZOFiles -CommandType Function
            # The variables have unusual names because the mock body finds variables by name through the script under test too, which has its own $Refusal
            # Get a real refusal from OZOFiles, by creating a folder under a junction on the TestDrive, so the error ID has the form the module really uses ("OZOFilesParentIsLink,New-OZODirectoryWithSecurity"), not a bare ID
            $Target = Join-Path -Path (Get-OZOTestState).Root -ChildPath "elsewhere"
            $null = New-Item -ItemType Directory -Path $Target
            $Link = Join-Path -Path (Get-OZOTestState).Root -ChildPath "linked"
            $null = New-Item -ItemType Junction -Path $Link -Target $Target
            Try {
                Try {
                    $null = & $OZOTestRealNewDirectory -LiteralPath (Join-Path -Path $Link -ChildPath "Mount") -Security (New-OZOAdminOnlyDirectorySecurity) -Confirm:$false -ErrorAction Stop
                    throw "New-OZODirectoryWithSecurity didn't refuse the junction"
                } Catch {
                    $OZOTestMountRefusal = $_
                }
                $OZOTestMountRefusal.FullyQualifiedErrorId | Should -BeExactly "OZOFilesParentIsLink,New-OZODirectoryWithSecurity"
                Mock -CommandName New-OZODirectoryWithSecurity -MockWith { If ($LiteralPath -ne $Mount) { return (& $OZOTestRealNewDirectory -LiteralPath $LiteralPath -Security $Security -CreateParents:$CreateParents -Confirm:$false -ErrorAction Stop) }; throw $OZOTestMountRefusal }
                $Run = Invoke-Run -Parameters $script:Parameters
            } Finally {
                [System.IO.Directory]::Delete($Link)
            }
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -BeLike ("Refusing to create the lab folder '*' through a link: '" + $Link + "' is a junction*Choose a -LabPath on a drive letter with no links*")
            (Get-Step $Run "LabResources").Message | Should -Not -Match "after saving any files you changed"
            Should -Invoke -CommandName New-OZODirectoryWithSecurity -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq $Mount }
        }
        It "keeps the old advice for any other failure to create Mount in an existing lab folder" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Mount = Join-Path -Path $script:LabPath -ChildPath "Mount"
            Remove-Item -LiteralPath $Mount
            # Keep the real function, so the mock can pass every other folder to it; a module-qualified name would reach the mock again
            $Real = Get-Command -Name New-OZODirectoryWithSecurity -Module OZOFiles -CommandType Function
            Mock -CommandName New-OZODirectoryWithSecurity -MockWith { If ($LiteralPath -ne $Mount) { return (& $Real -LiteralPath $LiteralPath -Security $Security -CreateParents:$CreateParents -Confirm:$false -ErrorAction Stop) }; throw "Injected disk failure" }
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Message | Should -Match "Unable to update '.*' \(Injected disk failure\)\. Run this script again; if the error repeats, remove"
            Should -Invoke -CommandName New-OZODirectoryWithSecurity -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq $Mount }
        }
        It "makes Administrators the owner of every item it copied, before moving the release into place (PaulBlart L2)" {
            $null = Invoke-Run -Parameters $script:Parameters
            Should -Invoke -CommandName Set-Acl -ParameterFilter { $LiteralPath -like ($script:LabPath + ".*.partial\Builds\Windows Client\OZO AD Lab") -and $AclObject.GetOwner([System.Security.Principal.SecurityIdentifier]).Value -eq "S-1-5-32-544" } -Times 1 -Exactly
            Should -Invoke -CommandName Set-Acl -ParameterFilter { $LiteralPath -like ($script:LabPath + ".*.partial\README.md") } -Times 1 -Exactly
        }
        It "regression: refuses an existing folder that isn't owned by Administrators or SYSTEM, and changes nothing (PaulBlart L2)" {
            $null = Invoke-Run -Parameters $script:Parameters
            (Get-OZOTestState).Owners[$script:LabPath] = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match "isn't owned by Administrators or SYSTEM"
            (Get-Step $Run "EvaluationISOs").Status | Should -Be "Skipped"
            Should -Invoke -CommandName Set-Acl -Times 0 -Exactly -ParameterFilter { $LiteralPath -eq $script:LabPath }
        }
        It "regression: refuses a folder other accounts can change that holds an item another account owns, and changes nothing" {
            $null = Invoke-Run -Parameters $script:Parameters
            (Get-OZOTestState).Acls.Clear()
            (Get-OZOTestState).Acl = (New-OZOTestLooseAcl)
            $Planted = Join-Path -Path $script:LabPath -ChildPath "Builds\Windows Client\OZO AD Lab"
            (Get-OZOTestState).Owners[$Planted] = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match "\(S-1-5-11\) has permissions on"
            Should -Invoke -CommandName Set-Acl -Times 0 -Exactly -ParameterFilter { $LiteralPath -eq $script:LabPath }
        }
        It "doesn't check who owns an item inside a trusted admin-only folder, because only administrators can have made another account its owner (D12)" {
            $null = Invoke-Run -Parameters $script:Parameters
            (Get-OZOTestState).Owners[(Join-Path -Path $script:LabPath -ChildPath "ISO")] = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Satisfied"
        }
        It "regression: keeps a complete folder that is admin-only, and downloads nothing (the old script refused to rerun)" {
            $null = Invoke-Run -Parameters $script:Parameters
            (Get-OZOTestState).Acl = (New-OZOTestAdminOnlyAcl)
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Satisfied"
            Should -Invoke -CommandName Invoke-RestMethod -Times 1 -Exactly
        }
        It "regression: refuses an existing complete folder that other users can change, even when Administrators own every item, and doesn't tighten it (PaulBlart step 4 B)" {
            $null = Invoke-Run -Parameters $script:Parameters
            (Get-OZOTestState).Acls.Clear()
            (Get-OZOTestState).Acl = (New-OZOTestLooseAcl)
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("Refusing to use '" + $script:LabPath + "': NT AUTHORITY\Authenticated Users (S-1-5-11) has permissions on"))
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("icacls """ + $script:LabPath + """ /remove:g *S-1-5-11 /T /C"))
            (Get-Step $Run "EvaluationISOs").Status | Should -Be "Skipped"
            Should -Invoke -CommandName Set-Acl -Times 0 -Exactly -ParameterFilter { $LiteralPath -eq $script:LabPath }
            $Run.ExitCode | Should -Be 1
        }
        It "regression: refuses a lab folder that is itself a junction (PaulBlart step 4 C)" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Real = $script:LabPath + "-real"
            Rename-Item -LiteralPath $script:LabPath -NewName (Split-Path -Path $Real -Leaf)
            $null = New-Item -ItemType Junction -Path $script:LabPath -Target $Real
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("Refusing to use '" + $script:LabPath + "': it is a junction or symbolic link"))
            (Get-Step $Run "EvaluationISOs").Status | Should -Be "Skipped"
            [System.IO.Directory]::Delete($script:LabPath)
        }
        It "regression: refuses an admin-only folder that holds a junction, although it doesn't walk it for owners (PaulBlart step 4 C)" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Target = Join-Path -Path (Get-OZOTestState).Root -ChildPath "elsewhere"
            $null = New-Item -ItemType Directory -Path $Target
            $Link = Join-Path -Path $script:LabPath -ChildPath "WIM\Windows Client\link"
            $null = New-Item -ItemType Junction -Path $Link -Target $Target
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("'" + $Link + "' is a junction or symbolic link"))
            (Get-Step $Run "EvaluationISOs").Status | Should -Be "Skipped"
            [System.IO.Directory]::Delete($Link)
        }
        It "refuses a lab folder that holds a hidden junction at <Item>" -ForEach @(
            @{ Item = "Builds\Windows Client\OZO AD Lab\link" }
            @{ Item = "link" }
        ) {
            $null = Invoke-Run -Parameters $script:Parameters
            $Target = Join-Path -Path (Get-OZOTestState).Root -ChildPath "elsewhere"
            $null = New-Item -ItemType Directory -Path $Target
            $Link = Join-Path -Path $script:LabPath -ChildPath $Item
            $null = New-Item -ItemType Junction -Path $Link -Target $Target
            [System.IO.File]::SetAttributes($Link, ([System.IO.File]::GetAttributes($Link) -bor [System.IO.FileAttributes]::Hidden))
            # Make sure the junction itself is hidden, or a listing without -Force would find it
            [System.IO.File]::GetAttributes($Link).HasFlag(([System.IO.FileAttributes]::Hidden -bor [System.IO.FileAttributes]::ReparsePoint)) | Should -BeTrue
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("'" + $Link + "' is a junction or symbolic link"))
            [System.IO.Directory]::Delete($Link)
        }
        It "refuses a lab folder when it can't read the permissions of an item in it" {
            $null = Invoke-Run -Parameters $script:Parameters
            Mock -CommandName Get-Acl -MockWith { throw "Injected Get-Acl failure" } -ParameterFilter { $LiteralPath -eq ((Get-OZOTestState).Root + "\ozo-lab\ISO") }
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("Unable to check '" + $script:LabPath + "' (Injected Get-Acl failure)"))
            (Get-Step $Run "EvaluationISOs").Status | Should -Be "Skipped"
            (Get-Step $Run "LinuxISOs").Status | Should -Be "Skipped"
            $Run.ExitCode | Should -Be 1
        }
        It "fails, and creates no lab folder, when the new staging folder <Problem>" -ForEach @(
            @{ Problem = "is owned by another account"; OwnerSid = "S-1-5-11"; Loose = $false }
            @{ Problem = "can be changed by another account"; OwnerSid = "S-1-5-32-544"; Loose = $true }
        ) {
            # Keep what the fake Get-Acl returns for the staging folder in the fake host, because $script: in a mock is the script under test's scope
            $Acl = New-OZOTestAdminOnlyAcl
            If ($Loose -eq $true) { $Acl = New-OZOTestLooseAcl }
            $Acl.SetOwner((New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList $OwnerSid))
            Get-OZOTestState | Add-Member -MemberType NoteProperty -Name StagingAcl -Value $Acl
            Mock -CommandName Get-Acl -MockWith { (Get-OZOTestState).StagingAcl } -ParameterFilter { $LiteralPath -like ((Get-OZOTestState).Root + "\ozo-lab.*.partial") }
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match "was created or changed by another account"
            Test-Path -LiteralPath $script:LabPath | Should -BeFalse
            $Run.ExitCode | Should -Be 1
        }
        It "fails, and creates no lab folder, when a hidden file appears in the new staging folder while it is being created" {
            # The fake Get-Acl also plants the file, as another process could between the folder's creation and the script's check that it is empty
            Mock -CommandName Get-Acl -MockWith {
                $Planted = Join-Path -Path $LiteralPath -ChildPath "planted.txt"
                If ([System.IO.File]::Exists($Planted) -eq $false) {
                    [System.IO.File]::WriteAllText($Planted, "planted")
                    [System.IO.File]::SetAttributes($Planted, [System.IO.FileAttributes]::Hidden)
                }
                $Security = New-OZOTestAdminOnlyAcl
                $Security.SetOwner((New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList "S-1-5-32-544"))
                $Security
            } -ParameterFilter { $LiteralPath -like ((Get-OZOTestState).Root + "\ozo-lab.*.partial") }
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match "was changed by another process"
            Test-Path -LiteralPath $script:LabPath | Should -BeFalse
            $Run.ExitCode | Should -Be 1
        }
        It "refuses a Mount folder that is itself a junction (PaulBlart step 4 C)" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Target = Join-Path -Path (Get-OZOTestState).Root -ChildPath "elsewhere"
            $null = New-Item -ItemType Directory -Path $Target
            $Mount = Join-Path -Path $script:LabPath -ChildPath "Mount"
            Remove-Item -LiteralPath $Mount
            $null = New-Item -ItemType Junction -Path $Mount -Target $Target
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("'" + $Mount + "' is a junction or symbolic link"))
            [System.IO.Directory]::Delete($Mount)
        }
        It "doesn't search inside Mount, where a Windows image left mounted holds junctions of its own" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Target = Join-Path -Path (Get-OZOTestState).Root -ChildPath "elsewhere"
            $null = New-Item -ItemType Directory -Path $Target
            $Link = Join-Path -Path $script:LabPath -ChildPath "Mount\Documents and Settings"
            $null = New-Item -ItemType Junction -Path $Link -Target $Target
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Satisfied"
            [System.IO.Directory]::Delete($Link)
        }
        It "regression: fails, and doesn't move the release inside it, when the lab folder appears during the download (PaulBlart step 4 A)" {
            # The fake download also creates the lab folder, as another account could while the release downloads
            Mock -CommandName Save-OZODownload -MockWith {
                Set-Content -LiteralPath $OutFile -Value $Uri -NoNewline -Encoding Ascii
                If ([String]$Uri -eq "https://zip.invalid/zipball") {
                    $null = New-Item -ItemType Directory -Path $script:LabPath
                    (Get-OZOTestState).Owners[$script:LabPath] = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
                }
            }
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "EvaluationISOs").Status | Should -Be "Skipped"
            # The folder that appeared is left alone and empty: nothing was moved inside it
            Test-Path -LiteralPath $script:LabPath -PathType Container | Should -BeTrue
            @(Get-ChildItem -LiteralPath $script:LabPath -Recurse -Force).Count | Should -Be 0
            # The staging folder is removed
            @(Get-ChildItem -LiteralPath (Get-OZOTestState).Root -Filter "*.partial").Count | Should -Be 0
            $Run.ExitCode | Should -Be 1
        }
        It "fails without downloading when the folder exists but is incomplete" {
            $null = New-Item -ItemType Directory -Path (Join-Path -Path $script:LabPath -ChildPath "Builds\Windows Client") -Force
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Message | Should -Match "is incomplete \(missing Builds\\Windows Server"
            (Get-Step $Run "EvaluationISOs").Status | Should -Be "Skipped"
            Should -Invoke -CommandName Invoke-RestMethod -Times 0 -Exactly
        }
        It "regression: creates a missing Mount in an existing admin-only folder, owned by Administrators, and says so (D19)" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Mount = Join-Path -Path $script:LabPath -ChildPath "Mount"
            Remove-Item -LiteralPath $Mount
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Changed"
            (Get-Step $Run "LabResources").Message | Should -Match "updated it \(create Mount"
            Test-Path -LiteralPath $Mount -PathType Container | Should -BeTrue
            $Created = @((Get-OZOTestState).NewDirectories | Where-Object { $_.Path -eq $Mount })
            $Created.Count | Should -Be 1
            $Created[0].AdminOnly | Should -BeTrue
            Should -Invoke -CommandName Set-Acl -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq $Mount -and $AclObject.GetOwner([System.Security.Principal.SecurityIdentifier]).Value -eq "S-1-5-32-544" }
            # The operator layout from the first run is already there, so the folder's own permissions aren't changed again, and nothing is downloaded again
            Should -Invoke -CommandName Set-Acl -Times 0 -Exactly -ParameterFilter { $LiteralPath -eq $script:LabPath }
            Should -Invoke -CommandName Invoke-RestMethod -Times 1 -Exactly
            (Get-Step $Run "EvaluationISOs").Status | Should -Not -Be "Skipped"
            $Run.ExitCode | Should -Not -Be 1
        }
        It "doesn't create a missing Mount in a folder it refuses (D19)" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Mount = Join-Path -Path $script:LabPath -ChildPath "Mount"
            Remove-Item -LiteralPath $Mount
            (Get-OZOTestState).Acls.Clear()
            (Get-OZOTestState).Acl = (New-OZOTestLooseAcl)
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match "\(S-1-5-11\) has permissions on"
            Test-Path -LiteralPath $Mount | Should -BeFalse
        }
        It "declines to create a missing Mount with -WhatIf (D19)" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Mount = Join-Path -Path $script:LabPath -ChildPath "Mount"
            Remove-Item -LiteralPath $Mount
            $script:Parameters.WhatIf = $true
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Declined"
            (Get-Step $Run "LabResources").Message | Should -Match "would update it \(create Mount"
            Test-Path -LiteralPath $Mount | Should -BeFalse
        }
        It "still fails, and creates no Mount, when another item is missing as well (D19)" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Mount = Join-Path -Path $script:LabPath -ChildPath "Mount"
            Remove-Item -LiteralPath $Mount
            Remove-Item -LiteralPath (Join-Path -Path $script:LabPath -ChildPath "ISO") -Recurse -Force
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("is incomplete (missing ISO)."))
            (Get-Step $Run "EvaluationISOs").Status | Should -Be "Skipped"
            Test-Path -LiteralPath $Mount | Should -BeFalse
        }
        It "fails when -LabPath is a file" {
            Set-Content -LiteralPath $script:LabPath -Value "file"
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Message | Should -Match "is a file"
        }
        It "fails, creates no lab folder and cleans up when <Case>" -ForEach @(
            @{ Case = "the archive has two top-level folders"; Setup = { (Get-OZOTestState).ArchiveFolders = @("a", "b") }; Pattern = "exactly one top-level folder" }
            @{ Case = "the release is incomplete"; Setup = { (Get-OZOTestState).ArchiveIncomplete = $true }; Pattern = "the release is missing" }
            @{ Case = "the release has no zipball"; Setup = { (Get-OZOTestState).Release = [PSCustomObject]@{ name = "x" } }; Pattern = "no zipball_url" }
            @{ Case = "the download fails"; Setup = { (Get-OZOTestState).FailDownloads.Add("https://zip.invalid/zipball") }; Pattern = "Injected download failure" }
            @{ Case = "the copy fails"; Setup = { Mock -CommandName Copy-Item -MockWith { Write-Error -Message "Injected copy failure" } }; Pattern = "Injected copy failure" }
        ) {
            . $Setup
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match $Pattern
            Test-Path -LiteralPath $script:LabPath | Should -BeFalse
            @(Get-ChildItem -LiteralPath (Get-OZOTestState).Root -Filter "*.partial").Count | Should -Be 0
            @(Get-ChildItem -LiteralPath (Get-OZOTestState).Temp).Count | Should -Be 0
        }
        It "regression: fails, and creates no lab folder, when <Case> (PaulBlart L3)" -ForEach @(
            @{ Case = "the archive folder has an unexpected name"; Folder = "someone-else-Repo-abc"; Commit = "0123abcdef0123abcdef0123abcdef0123abcdef"; Pattern = "not onezeroone-dev-OZO-Lab-<commit>" }
            @{ Case = "the archive is from another commit"; Folder = "onezeroone-dev-OZO-Lab-fedcba9"; Commit = "0123abcdef0123abcdef0123abcdef0123abcdef"; Pattern = "from commit fedcba9, not the pinned commit 0123abcdef" }
            @{ Case = "the script still has the release-step placeholder"; Folder = "onezeroone-dev-OZO-Lab-0123abc"; Commit = "SET-AT-RELEASE"; Pattern = "no pinned OZO Lab release commit \(-LabReleaseCommit is 'SET-AT-RELEASE'\)" }
        ) {
            (Get-OZOTestState).ArchiveFolders = @($Folder)
            $script:Parameters.LabReleaseCommit = $Commit
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match $Pattern
            Test-Path -LiteralPath $script:LabPath | Should -BeFalse
            $Run.ExitCode | Should -Be 1
        }
        It "accepts the pinned commit, short or full, before and after the repository rename: <Folder> with <Commit>" -ForEach @(
            @{ Folder = "onezeroone-dev-OZO-AD-Lab-c2cf30e"; Commit = "c2cf30e" }
            @{ Folder = "onezeroone-dev-OZO-Lab-0123abc"; Commit = "0123abcdef0123abcdef0123abcdef0123abcdef" }
            @{ Folder = "onezeroone-dev-OZO-Lab-0123abcdef"; Commit = "0123ABC" }
        ) {
            (Get-OZOTestState).ArchiveFolders = @($Folder)
            $script:Parameters.LabReleaseCommit = $Commit
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Changed"
        }
        It "regression: never deletes anything else in %TEMP% (PaulBlart L1)" {
            $Decoy = Join-Path -Path (Get-OZOTestState).Temp -ChildPath "onezeroone-dev-OZO-AD-Lab-decoy"
            $null = New-Item -ItemType Directory -Path $Decoy
            $null = Invoke-Run -Parameters $script:Parameters
            Test-Path -LiteralPath $Decoy | Should -BeTrue
        }
        It "regression: downloads and expands the archive in the temporary folder, and only saves a copy at -LabZipPath (D15)" {
            $script:Parameters.LabZipPath = Join-Path -Path (Get-OZOTestState).Root -ChildPath "ozo-lab.zip"
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Changed"
            Should -Invoke -CommandName Save-OZODownload -Times 0 -Exactly -ParameterFilter { $OutFile -like ($script:Parameters.LabZipPath + "*") }
            Should -Invoke -CommandName Expand-Archive -Times 1 -Exactly -ParameterFilter { $LiteralPath -like ((Get-OZOTestState).Temp + "\ozo-lab-*\ozo-lab.zip") }
            Should -Invoke -CommandName Expand-Archive -Times 0 -Exactly -ParameterFilter { $LiteralPath -eq $script:Parameters.LabZipPath }
            Get-Content -LiteralPath $script:Parameters.LabZipPath -Raw | Should -Be "https://zip.invalid/zipball"
        }
        It "regression: expands the archive without passing -Confirm, which makes Windows PowerShell 5.1's Expand-Archive ask before creating each folder (D32)" {
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Changed"
            Should -Invoke -CommandName Expand-Archive -Times 1 -Exactly
            Should -Invoke -CommandName Expand-Archive -Times 0 -Exactly -ParameterFilter { $PesterBoundParameters.ContainsKey("Confirm") }
        }
        It "doesn't save a copy at -LabZipPath of a release it refused (D15)" {
            $script:Parameters.LabZipPath = Join-Path -Path (Get-OZOTestState).Root -ChildPath "ozo-lab.zip"
            (Get-OZOTestState).ArchiveFolders = @("onezeroone-dev-OZO-Lab-fedcba9")
            $null = Invoke-Run -Parameters $script:Parameters
            Test-Path -LiteralPath $script:Parameters.LabZipPath | Should -BeFalse
        }
        It "warns about the older C:\ozo-ad-lab folder when the default -LabPath is used, and leaves it alone" {
            # Point SystemDrive at the TestDrive, so the default -LabPath and the legacy folder are both there
            $Env:SystemDrive = (Get-OZOTestState).Root
            $Legacy = Join-Path -Path (Get-OZOTestState).Root -ChildPath "ozo-ad-lab"
            $null = New-Item -ItemType Directory -Path $Legacy
            $script:Parameters.Remove("LabPath")
            $Run = Invoke-Run -Parameters $script:Parameters
            ((Get-OZOTestLogMessage -Level Warning) -join " ") | Should -Match ([Regex]::Escape("Found the older folder '" + $Legacy + "'"))
            (Get-Step $Run "LabResources").Status | Should -Be "Changed"
            Test-Path -LiteralPath (Join-Path -Path (Get-OZOTestState).Root -ChildPath "ozo-lab\Mount") | Should -BeTrue
            @(Get-ChildItem -LiteralPath $Legacy).Count | Should -Be 0
        }
        It "declines with -WhatIf and creates nothing" {
            $script:Parameters.WhatIf = $true
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Declined"
            (Get-Step $Run "EvaluationISOs").Status | Should -Be "Skipped"
            Test-Path -LiteralPath $script:LabPath | Should -BeFalse
            Should -Invoke -CommandName Invoke-RestMethod -Times 0 -Exactly
            Should -Invoke -CommandName Save-OZODownload -Times 0 -Exactly
        }
    }

    Describe "Operator access to the lab folder (D20)" {
        BeforeAll {
            # Use the built-in Administrator account (RID 500) as the other account, as the -Member tests do; it isn't in the fake Administrators group
            $Current = [Security.Principal.WindowsIdentity]::GetCurrent()
            $script:CurrentSid = $Current.User.Value
            $script:OtherSid = ($Current.User.AccountDomainSid.Value + "-500")
            If ($script:OtherSid -eq $script:CurrentSid) { $script:OtherSid = ($Current.User.AccountDomainSid.Value + "-503") }
            # Get-AclFor function; returns the access list the fake Set-Acl recorded for a path
            Function Get-AclFor {
                Param ([String]$Path)
                (Get-OZOTestState).Acls[$Path]
            }
            # Get-Grant function; adds up a SID's explicit Allow rights on an ACL for the item itself, files inside and folders inside, independently of the script
            Function Get-Grant {
                Param ($Acl, [String]$Sid)
                $Grant = [PSCustomObject]@{ Self = [Int64]0; Files = [Int64]0; Folders = [Int64]0 }
                ForEach ($Rule in @($Acl.GetAccessRules($true, $false, [System.Security.Principal.SecurityIdentifier]))) {
                    If ($Rule.IdentityReference.Value -ne $Sid -or "$($Rule.AccessControlType)" -ne "Allow") { continue }
                    [Int64] $Mask = [Int32]$Rule.FileSystemRights
                    If (($Rule.PropagationFlags -band [System.Security.AccessControl.PropagationFlags]::InheritOnly) -eq 0) { $Grant.Self = $Grant.Self -bor $Mask }
                    If (($Rule.InheritanceFlags -band [System.Security.AccessControl.InheritanceFlags]::ObjectInherit) -ne 0) { $Grant.Files = $Grant.Files -bor $Mask }
                    If (($Rule.InheritanceFlags -band [System.Security.AccessControl.InheritanceFlags]::ContainerInherit) -ne 0) { $Grant.Folders = $Grant.Folders -bor $Mask }
                }
                $Grant
            }
            # Edit-SelfRule function; replaces an account's entries that apply only to a folder itself (no inheritance) with one entry of the given rights, in the access list the fake Get-Acl returns
            Function Edit-SelfRule {
                Param ([String]$Path, [String]$Sid, [System.Security.AccessControl.FileSystemRights]$Rights)
                $Acl = Get-AclFor $Path
                ForEach ($Rule in @($Acl.GetAccessRules($true, $false, [System.Security.Principal.SecurityIdentifier]))) {
                    If ($Rule.IdentityReference.Value -eq $Sid -and [Int32]$Rule.InheritanceFlags -eq 0) { $null = $Acl.RemoveAccessRuleSpecific($Rule) }
                }
                $Acl.AddAccessRule((New-Object -TypeName System.Security.AccessControl.FileSystemAccessRule -ArgumentList (New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList $Sid), $Rights, "None", "None", "Allow"))
            }
            # Rights, from the FileSystemRights enumeration
            $script:Read = [Int64][System.Security.AccessControl.FileSystemRights]::ReadAndExecute
            $script:Modify = [Int64][System.Security.AccessControl.FileSystemRights]::Modify
            $script:Delete = [Int64][System.Security.AccessControl.FileSystemRights]::Delete
            $script:Create = [Int64]([System.Security.AccessControl.FileSystemRights]::CreateFiles -bor [System.Security.AccessControl.FileSystemRights]::CreateDirectories)
        }
        BeforeEach {
            $script:Parameters = New-OZOTestEnvironment -Mode Customization
            $script:LabPath = $script:Parameters.LabPath
        }
        It "regression: gives the operator, on each Builds folder itself, exactly create files and folders and write attributes and extended attributes, as File Explorer's New menu needs" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Expected = [Int64]([System.Security.AccessControl.FileSystemRights]::WriteData -bor [System.Security.AccessControl.FileSystemRights]::AppendData -bor [System.Security.AccessControl.FileSystemRights]::WriteExtendedAttributes -bor [System.Security.AccessControl.FileSystemRights]::WriteAttributes)
            ForEach ($Build in @("Builds\Windows Client", "Builds\Windows Server", "Builds\AlmaLinux", "Builds\Debian")) {
                $Grant = Get-Grant -Acl (Get-AclFor (Join-Path -Path $script:LabPath -ChildPath $Build)) -Sid $script:CurrentSid
                # .NET adds Synchronize to every Allow entry; it grants no write
                ($Grant.Self -band (-bnot [Int64]0x100000)) | Should -Be $Expected -Because "$Build itself"
            }
        }
        It "regression: adds the New menu rights to a folder with the earlier D20 layout, reports Changed, and a rerun is Satisfied" {
            $null = Invoke-Run -Parameters $script:Parameters
            # Turn Builds\Windows Client back into the earlier layout: create files and folders only on the folder itself
            $Build = Join-Path -Path $script:LabPath -ChildPath "Builds\Windows Client"
            $Acl = Get-AclFor $Build
            ForEach ($Rule in @($Acl.GetAccessRules($true, $false, [System.Security.Principal.SecurityIdentifier]))) {
                If ($Rule.IdentityReference.Value -eq $script:CurrentSid -and [Int32]$Rule.InheritanceFlags -eq 0) { $null = $Acl.RemoveAccessRuleSpecific($Rule) }
            }
            $Acl.AddAccessRule((New-Object -TypeName System.Security.AccessControl.FileSystemAccessRule -ArgumentList (New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList $script:CurrentSid), ([System.Security.AccessControl.FileSystemRights]6), "None", "None", "Allow"))
            ((Get-Grant -Acl (Get-AclFor $Build) -Sid $script:CurrentSid).Self -band (-bnot [Int64]0x100000)) | Should -Be 6
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Changed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("edit Builds\Windows Client"))
            (Get-Step $Run "LabResources").Message | Should -Not -Match ([Regex]::Escape("edit Builds\Windows Server"))
            ((Get-Grant -Acl (Get-AclFor $Build) -Sid $script:CurrentSid).Self -band (-bnot [Int64]0x100000)) | Should -Be 278
            $Rerun = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Rerun "LabResources").Status | Should -Be "Satisfied"
            # The default operator is a local administrator, so rights beyond the layout would only warn; none of the runs may warn about them
            ((Get-OZOTestLogMessage -Level Warning) -join " ") | Should -Not -Match "that this script doesn't give"
        }
        It "regression: gives the operator read and list on a new lab folder, before it is moved into place" {
            $null = Invoke-Run -Parameters $script:Parameters
            Should -Invoke -CommandName Set-Acl -Times 1 -Exactly -ParameterFilter { $LiteralPath -like ($script:LabPath + ".*.partial") -and $null -ne $AclObject.GetOwner([System.Security.Principal.SecurityIdentifier]) }
            $Grant = Get-Grant -Acl (Get-AclFor $script:LabPath) -Sid $script:CurrentSid
            ($Grant.Self -band $script:Read) | Should -Be $script:Read
            ($Grant.Files -band $script:Read) | Should -Be $script:Read
            ($Grant.Folders -band $script:Read) | Should -Be $script:Read
            # Read and list only: nothing beyond ReadAndExecute and Synchronize
            ($Grant.Self -bor $Grant.Files -bor $Grant.Folders) -band (-bnot ($script:Read -bor 1048576)) | Should -Be 0
            (Get-AclFor $script:LabPath).AreAccessRulesProtected | Should -BeTrue
        }
        It "regression: lets the operator create in Builds\<_> and modify what's inside, without DELETE on the folder itself, and limits OWNER RIGHTS to Modify" -ForEach @("Windows Client", "Windows Server", "AlmaLinux", "Debian") {
            $null = Invoke-Run -Parameters $script:Parameters
            Should -Invoke -CommandName Set-Acl -Times 1 -Exactly -ParameterFilter { $LiteralPath -like ($script:LabPath + ".*.partial\Builds\" + $_) -and $null -eq $AclObject.GetOwner([System.Security.Principal.SecurityIdentifier]) }
            $Acl = Get-AclFor (Join-Path -Path $script:LabPath -ChildPath ("Builds\" + $_))
            $Grant = Get-Grant -Acl $Acl -Sid $script:CurrentSid
            ($Grant.Self -band $script:Create) | Should -Be $script:Create
            ($Grant.Self -band $script:Delete) | Should -Be 0
            ($Grant.Files -band $script:Modify) | Should -Be $script:Modify
            ($Grant.Folders -band $script:Modify) | Should -Be $script:Modify
            # Modify inside, and nothing beyond Modify and Synchronize
            (($Grant.Files -bor $Grant.Folders) -band (-bnot ($script:Modify -bor 0x100000))) | Should -Be 0
            $Owner = Get-Grant -Acl $Acl -Sid "S-1-3-4"
            $Owner.Self | Should -Be 0
            ($Owner.Files -band $script:Modify) | Should -Be $script:Modify
            ($Owner.Files -bor $Owner.Folders) -band (-bnot ($script:Modify -bor 1048576)) | Should -Be 0
        }
        It "regression: creates Mount admin-only in the staging folder, and gives the operator nothing in ISO or WIM" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Created = @((Get-OZOTestState).NewDirectories | Where-Object { $_.Path -like ($script:LabPath + ".*.partial\Mount") })
            $Created.Count | Should -Be 1
            $Created[0].AdminOnly | Should -BeTrue
            ForEach ($Item in @("ISO", "WIM", "WIM\Windows Client", "Mount")) {
                Should -Invoke -CommandName Set-Acl -Times 0 -Exactly -ParameterFilter { $LiteralPath -like ($script:LabPath + ".*.partial\" + $Item) -and $null -eq $AclObject.GetOwner([System.Security.Principal.SecurityIdentifier]) }
            }
        }
        It "regression: gives the access to the account the desktop is signed in as when that account is chosen, not to the elevated account" {
            (Get-OZOTestState).DesktopSid = $script:OtherSid
            (Get-OZOTestState).YesNo = "y"
            (Get-OZOTestState).GroupMembers.Clear()
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Changed"
            (Get-Grant -Acl (Get-AclFor $script:LabPath) -Sid $script:OtherSid).Self | Should -Not -Be 0
            (Get-Grant -Acl (Get-AclFor $script:LabPath) -Sid $script:CurrentSid).Self | Should -Be 0
            $Grant = Get-Grant -Acl (Get-AclFor (Join-Path -Path $script:LabPath -ChildPath "Builds\Windows Client")) -Sid $script:OtherSid
            ($Grant.Files -band $script:Modify) | Should -Be $script:Modify
            ($Grant.Folders -band $script:Modify) | Should -Be $script:Modify
            (($Grant.Files -bor $Grant.Folders) -band (-bnot ($script:Modify -bor 0x100000))) | Should -Be 0
            # This operator isn't a local administrator, so a rerun would refuse any permission beyond the layout; Satisfied shows there are none
            $Rerun = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Rerun "LabResources").Status | Should -Be "Satisfied"
        }
        It "regression: migrates an existing strictly admin-only folder after checking it, and keeps its files" {
            $null = Invoke-Run -Parameters $script:Parameters
            (Get-OZOTestState).Acls.Clear()
            $Kept = Join-Path -Path $script:LabPath -ChildPath "Builds\Windows Client\OZO AD Lab\edited.xml"
            Set-Content -LiteralPath $Kept -Value "operator's edit"
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Changed"
            (Get-Step $Run "LabResources").Message | Should -Match "updated it \(let .+ read the lab folder; let .+ edit Builds\\Windows Client; let .+ edit Builds\\Windows Server; let .+ edit Builds\\AlmaLinux; let .+ edit Builds\\Debian\)"
            Should -Invoke -CommandName Set-Acl -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq $script:LabPath }
            (Get-Grant -Acl (Get-AclFor $script:LabPath) -Sid $script:CurrentSid).Self | Should -Not -Be 0
            Get-Content -LiteralPath $Kept -Raw | Should -Match "operator's edit"
            Should -Invoke -CommandName Invoke-RestMethod -Times 1 -Exactly
            # A rerun finds nothing to do
            $Again = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Again "LabResources").Status | Should -Be "Satisfied"
            # The default operator is a local administrator, so rights beyond the layout would only warn; none of the runs may warn about them
            ((Get-OZOTestLogMessage -Level Warning) -join " ") | Should -Not -Match "that this script doesn't give"
        }
        It "declines the migration with -WhatIf and changes nothing" {
            $null = Invoke-Run -Parameters $script:Parameters
            (Get-OZOTestState).Acls.Clear()
            $script:Parameters.WhatIf = $true
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Declined"
            (Get-Step $Run "LabResources").Message | Should -Match "would update it \(let "
            (Get-OZOTestState).Acls.ContainsKey($script:LabPath) | Should -BeFalse
        }
        It "regression: makes an inherited Mount admin-only when it migrates a folder" {
            $null = Invoke-Run -Parameters $script:Parameters
            (Get-OZOTestState).Acls.Clear()
            $Mount = Join-Path -Path $script:LabPath -ChildPath "Mount"
            (Get-OZOTestState).Acls[$Mount] = New-Object -TypeName System.Security.AccessControl.DirectorySecurity
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Changed"
            (Get-Step $Run "LabResources").Message | Should -Match "make Mount admin-only"
            Should -Invoke -CommandName Set-Acl -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq $Mount -and $AclObject.AreAccessRulesProtected -eq $true -and $AclObject.GetOwner([System.Security.Principal.SecurityIdentifier]).Value -eq "S-1-5-32-544" }
        }
        It "fails, and doesn't change Mount, when an inherited Mount isn't empty" {
            $null = Invoke-Run -Parameters $script:Parameters
            (Get-OZOTestState).Acls.Clear()
            $Mount = Join-Path -Path $script:LabPath -ChildPath "Mount"
            (Get-OZOTestState).Acls[$Mount] = New-Object -TypeName System.Security.AccessControl.DirectorySecurity
            $null = New-Item -ItemType Directory -Path (Join-Path -Path $Mount -ChildPath "microsoft-windows-client-evaluation")
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match "Mount' isn't empty"
            Should -Invoke -CommandName Set-Acl -Times 0 -Exactly -ParameterFilter { $LiteralPath -eq $Mount }
        }
        It "regression: refuses a rerun for a different operator, naming both accounts, and changes nothing" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Before = (Get-AclFor $script:LabPath).GetSecurityDescriptorSddlForm("Access")
            (Get-OZOTestState).DesktopSid = $script:OtherSid
            (Get-OZOTestState).YesNo = "y"
            (Get-OZOTestState).GroupMembers.Clear()
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("(" + $script:CurrentSid + "), but this run's account is"))
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("(" + $script:OtherSid + "); the lab folder has one operator"))
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("icacls """ + $script:LabPath + """ /remove:g *" + $script:CurrentSid + " /T /C"))
            (Get-AclFor $script:LabPath).GetSecurityDescriptorSddlForm("Access") | Should -Be $Before
            (Get-Step $Run "EvaluationISOs").Message | Should -Match "fix the problem the LabResources step reports"
            $Run.ExitCode | Should -Be 1
        }
        It "regression: refuses a rerun for a different operator even when the previous operator is a local administrator" {
            $null = Invoke-Run -Parameters $script:Parameters
            # The previous operator, the running account, is listed as a local administrator
            @((Get-OZOTestState).AdminMembers | ForEach-Object { $_.SID }) | Should -Contain $script:CurrentSid
            (Get-OZOTestState).DesktopSid = $script:OtherSid
            (Get-OZOTestState).YesNo = "y"
            (Get-OZOTestState).GroupMembers.Clear()
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match "the lab folder has one operator"
            ((Get-OZOTestLogMessage -Level Warning) -join " ") | Should -Not -Match "that this script doesn't give"
            $Run.ExitCode | Should -Be 1
        }
        It "regression: refuses an extra permission for an account that isn't a local administrator, with the icacls command, and changes nothing" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Item = Join-Path -Path $script:LabPath -ChildPath "Builds\Windows Client\OZO AD Lab"
            (Get-OZOTestState).Acls[$Item] = New-OZOTestLooseAcl -Sid "S-1-5-32-545"
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("(S-1-5-32-545) has permissions on '" + $Item + "' that this script doesn't give"))
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("Remove them with: icacls """ + $script:LabPath + """ /remove:g *S-1-5-32-545 /T /C"))
            (Get-Step $Run "LabResources").Message | Should -Not -Match "Remove '"
            Should -Invoke -CommandName Set-Acl -Times 0 -Exactly -ParameterFilter { $LiteralPath -eq $Item }
        }
        It "refuses an extra permission when the Administrators group can't be listed, because the account may not be an administrator" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Item = Join-Path -Path $script:LabPath -ChildPath "Builds\Windows Client\OZO AD Lab"
            (Get-OZOTestState).Acls[$Item] = New-OZOTestLooseAcl -Sid "S-1-5-32-545"
            (Get-OZOTestState).AdminListFails = $true
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("(S-1-5-32-545) has permissions on '" + $Item + "' that this script doesn't give"))
        }
        It "accepts an extra permission for a local administrator, with a warning and the icacls command" {
            $null = Invoke-Run -Parameters $script:Parameters
            $AdminSid = "S-1-5-21-1111111111-2222222222-3333333333-1500"
            (Get-OZOTestState).AdminMembers.Add([PSCustomObject]@{ Name = "Admin2"; SID = $AdminSid; ObjectClass = "User" })
            $Item = Join-Path -Path $script:LabPath -ChildPath "ISO"
            (Get-OZOTestState).Acls[$Item] = New-OZOTestLooseAcl -Sid $AdminSid
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Satisfied"
            ((Get-OZOTestLogMessage -Level Warning) -join " ") | Should -Match ([Regex]::Escape("(" + $AdminSid + ") has permissions on '" + $Item + "' that this script doesn't give"))
            ((Get-OZOTestLogMessage -Level Warning) -join " ") | Should -Match ([Regex]::Escape("icacls """ + $script:LabPath + """ /remove:g *" + $AdminSid + " /T /C"))
        }
        It "regression: refuses when the operator has more than read and list on the lab folder itself" {
            (Get-OZOTestState).DesktopSid = $script:OtherSid
            (Get-OZOTestState).YesNo = "y"
            (Get-OZOTestState).GroupMembers.Clear()
            $null = Invoke-Run -Parameters $script:Parameters
            (Get-OZOTestState).Acls[$script:LabPath] = New-OZOTestLooseAcl -Sid $script:OtherSid
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("(" + $script:OtherSid + ") has permissions on '" + $script:LabPath + "'"))
        }
        It "regression: refuses OWNER RIGHTS with more than Modify in Builds\<_>" -ForEach @("Windows Client", "Windows Server", "AlmaLinux", "Debian") {
            $null = Invoke-Run -Parameters $script:Parameters
            $Build = Join-Path -Path $script:LabPath -ChildPath ("Builds\" + $_)
            (Get-OZOTestState).Acls[$Build] = New-OZOTestLooseAcl -Sid "S-1-3-4" -Rights FullControl
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("(S-1-3-4) has permissions on '" + $Build + "'"))
        }
        It "regression: refuses when the operator has more than Modify in Builds\<_>" -ForEach @("Windows Client", "Windows Server", "AlmaLinux", "Debian") {
            (Get-OZOTestState).DesktopSid = $script:OtherSid
            (Get-OZOTestState).YesNo = "y"
            (Get-OZOTestState).GroupMembers.Clear()
            $null = Invoke-Run -Parameters $script:Parameters
            $Build = Join-Path -Path $script:LabPath -ChildPath ("Builds\" + $_)
            (Get-OZOTestState).Acls[$Build] = New-OZOTestLooseAcl -Sid $script:OtherSid -Rights FullControl
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("(" + $script:OtherSid + ") has permissions on '" + $Build + "'"))
        }
        It "regression: refuses an operator who isn't a local administrator and has Modify on Builds\<_> itself, with the icacls command (D22)" -ForEach @("Windows Client", "Windows Server", "AlmaLinux", "Debian") {
            (Get-OZOTestState).DesktopSid = $script:OtherSid
            (Get-OZOTestState).YesNo = "y"
            (Get-OZOTestState).GroupMembers.Clear()
            $null = Invoke-Run -Parameters $script:Parameters
            $Build = Join-Path -Path $script:LabPath -ChildPath ("Builds\" + $_)
            Edit-SelfRule -Path $Build -Sid $script:OtherSid -Rights Modify
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("(" + $script:OtherSid + ") has permissions on '" + $Build + "' that this script doesn't give. Remove them with: icacls """ + $script:LabPath + """ /remove:g *" + $script:OtherSid + " /T /C Then run this script again"))
            # The account is this run's operator, so the message doesn't suggest that another account changed the folder
            (Get-Step $Run "LabResources").Message | Should -Not -Match "another account may have changed"
            Should -Invoke -CommandName Set-Acl -Times 0 -Exactly -ParameterFilter { $LiteralPath -eq $Build }
        }
        It "regression: warns, and still uses the folder, when the default operator (a local administrator) has Modify on a Builds folder itself (D22)" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Build = Join-Path -Path $script:LabPath -ChildPath "Builds\Windows Server"
            Edit-SelfRule -Path $Build -Sid $script:CurrentSid -Rights Modify
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Satisfied"
            $Warnings = (Get-OZOTestLogMessage -Level Warning) -join " "
            $Warnings | Should -Match ([Regex]::Escape("(" + $script:CurrentSid + ") has permissions on '" + $Build + "' that this script doesn't give"))
            $Warnings | Should -Match ([Regex]::Escape("icacls """ + $script:LabPath + """ /remove:g *" + $script:CurrentSid + " /T /C Then run this script again"))
        }
        It "regression: refuses the operator's Modify entry in a Builds folder that also applies to the folder itself, not inherit-only (D22)" {
            (Get-OZOTestState).DesktopSid = $script:OtherSid
            (Get-OZOTestState).YesNo = "y"
            (Get-OZOTestState).GroupMembers.Clear()
            $null = Invoke-Run -Parameters $script:Parameters
            $Build = Join-Path -Path $script:LabPath -ChildPath "Builds\Windows Client"
            # Replace all of the operator's entries on the folder with one Modify entry for the folder and everything in it
            (Get-OZOTestState).Acls[$Build] = New-OZOTestLooseAcl -Sid $script:OtherSid -Rights Modify
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("(" + $script:OtherSid + ") has permissions on '" + $Build + "'"))
        }
        It "regression: refuses an inherit-only entry in a Builds folder that gives <Name> more than Modify inside it (D22)" -ForEach @(@{ Name = "the operator"; Key = "Operator" }, @{ Name = "OWNER RIGHTS"; Key = "OwnerRights" }) {
            (Get-OZOTestState).DesktopSid = $script:OtherSid
            (Get-OZOTestState).YesNo = "y"
            (Get-OZOTestState).GroupMembers.Clear()
            $null = Invoke-Run -Parameters $script:Parameters
            $Sid = $script:OtherSid
            If ($Key -eq "OwnerRights") { $Sid = "S-1-3-4" }
            $Build = Join-Path -Path $script:LabPath -ChildPath "Builds\Windows Client"
            # Replace the account's inherit-only entries with one that gives FullControl to everything inside, and nothing on the folder itself
            $Acl = Get-AclFor $Build
            ForEach ($Rule in @($Acl.GetAccessRules($true, $false, [System.Security.Principal.SecurityIdentifier]))) {
                If ($Rule.IdentityReference.Value -eq $Sid -and [Int32]$Rule.InheritanceFlags -ne 0) { $null = $Acl.RemoveAccessRuleSpecific($Rule) }
            }
            $Acl.AddAccessRule((New-Object -TypeName System.Security.AccessControl.FileSystemAccessRule -ArgumentList (New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList $Sid), ([System.Security.AccessControl.FileSystemRights]::FullControl), "ContainerInherit,ObjectInherit", "InheritOnly", "Allow"))
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("(" + $Sid + ") has permissions on '" + $Build + "'"))
        }
        It "regression: refuses an OWNER RIGHTS Modify entry in a Builds folder that also applies to the folder itself (D22)" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Build = Join-Path -Path $script:LabPath -ChildPath "Builds\Windows Server"
            (Get-OZOTestState).Acls[$Build] = New-OZOTestLooseAcl -Sid "S-1-3-4" -Rights Modify
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("(S-1-3-4) has permissions on '" + $Build + "'"))
        }
        It "regression: refuses even the rights a Builds folder allows (0x116) on <_>, which isn't one of the four" -ForEach @("WIM\Windows Client", "Builds", "ISO", "Builds\Other") {
            $null = Invoke-Run -Parameters $script:Parameters
            $Item = Join-Path -Path $script:LabPath -ChildPath $_
            $null = New-Item -ItemType Directory -Path $Item -Force
            (Get-OZOTestState).DesktopSid = $script:OtherSid
            (Get-OZOTestState).YesNo = "y"
            (Get-OZOTestState).GroupMembers.Clear()
            (Get-OZOTestState).Acls.Clear()
            (Get-OZOTestState).Acls[$Item] = New-OZOTestLooseAcl -Sid $script:OtherSid -Rights ([System.Security.AccessControl.FileSystemRights]278)
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("(" + $script:OtherSid + ") has permissions on '" + $Item + "'"))
        }
        It "regression: refuses a lab folder that inherits permissions from the folder above it" {
            $null = Invoke-Run -Parameters $script:Parameters
            (Get-OZOTestState).Acls[$script:LabPath] = New-Object -TypeName System.Security.AccessControl.DirectorySecurity
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match "it inherits permissions from the folder above it"
        }
        It "regression: refuses Builds\<_> turned into a junction, as the operator could (D22)" -ForEach @("Windows Client", "Windows Server", "AlmaLinux", "Debian") {
            $null = Invoke-Run -Parameters $script:Parameters
            $Target = Join-Path -Path (Get-OZOTestState).Root -ChildPath "elsewhere"
            $null = New-Item -ItemType Directory -Path $Target
            $Link = Join-Path -Path $script:LabPath -ChildPath ("Builds\" + $_)
            Remove-Item -LiteralPath $Link -Recurse -Force
            $null = New-Item -ItemType Junction -Path $Link -Target $Target
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("'" + $Link + "' is a junction or symbolic link"))
            [System.IO.Directory]::Delete($Link)
        }
        It "warns, with how to get them, and still uses and grants the rest when an existing lab folder lacks <Names>" -ForEach @(
            @{ Names = "Builds\AlmaLinux and Builds\Debian"; Lacks = @("AlmaLinux", "Debian"); Has = "Builds\Windows Client and Builds\Windows Server" }
            @{ Names = "Builds\Debian"; Lacks = @("Debian"); Has = "Builds\Windows Client, Builds\Windows Server and Builds\AlmaLinux" }
        ) {
            $null = Invoke-Run -Parameters $script:Parameters
            (Get-OZOTestState).Acls.Clear()
            (Get-OZOTestState).Logger.Messages.Clear()
            ForEach ($Lack in $Lacks) { Remove-Item -LiteralPath (Join-Path -Path $script:LabPath -ChildPath ("Builds\" + $Lack)) -Recurse -Force }
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Changed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("can read it and edit " + $Has + "."))
            $Warnings = @(Get-OZOTestLogMessage -Level Warning | Where-Object { $_ -like "*doesn't have*" })
            $Warnings.Count | Should -Be 1
            $Warnings[0] | Should -Match ([Regex]::Escape("'" + $script:LabPath + "' doesn't have " + $Names + ", because"))
            $Warnings[0] | Should -Match ([Regex]::Escape("move '" + $script:LabPath + "' aside, run this script again"))
            $Warnings[0] | Should -Match "copy any changes you made in Builds into it"
            ((Get-Grant -Acl (Get-AclFor (Join-Path -Path $script:LabPath -ChildPath "Builds\Windows Server")) -Sid $script:CurrentSid).Files -band $script:Modify) | Should -Be $script:Modify
            ForEach ($Lack in $Lacks) {
                # The script neither creates the folder nor grants anything on it
                Test-Path -LiteralPath (Join-Path -Path $script:LabPath -ChildPath ("Builds\" + $Lack)) | Should -BeFalse
                (Get-OZOTestState).Acls.ContainsKey((Join-Path -Path $script:LabPath -ChildPath ("Builds\" + $Lack))) | Should -BeFalse
            }
            $Run.ExitCode | Should -Be 0
            # A rerun has nothing to do, and still warns
            (Get-OZOTestState).Logger.Messages.Clear()
            (Get-Step (Invoke-Run -Parameters $script:Parameters) "LabResources").Status | Should -Be "Satisfied"
            @(Get-OZOTestLogMessage -Level Warning | Where-Object { $_ -like "*doesn't have*" }).Count | Should -Be 1
        }
        It "warns, without saying to download it again, when a new release lacks the Linux Builds folders" {
            (Get-OZOTestState).ArchiveWithoutLinux = $true
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Changed"
            $Warnings = @(Get-OZOTestLogMessage -Level Warning | Where-Object { $_ -like "*doesn't have*" })
            $Warnings.Count | Should -Be 1
            $Warnings[0] | Should -Match ([Regex]::Escape("The OZO Lab release doesn't have Builds\AlmaLinux and Builds\Debian,"))
            $Warnings[0] | Should -Not -Match "aside"
        }
        It "names all four Builds folders, and warns about none, when the lab folder has them" {
            $Run = Invoke-Run -Parameters $script:Parameters
            $Rerun = Invoke-Run -Parameters $script:Parameters
            ForEach ($Each in @($Run, $Rerun)) {
                (Get-Step $Each "LabResources").Message | Should -Match ([Regex]::Escape("can read it and edit Builds\Windows Client, Builds\Windows Server, Builds\AlmaLinux and Builds\Debian."))
            }
            @(Get-OZOTestLogMessage -Level Warning | Where-Object { $_ -like "*doesn't have*" }).Count | Should -Be 0
        }
        It "regression: refuses a junction in Builds\Windows Client that the operator could have made" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Target = Join-Path -Path (Get-OZOTestState).Root -ChildPath "elsewhere"
            $null = New-Item -ItemType Directory -Path $Target
            $Link = Join-Path -Path $script:LabPath -ChildPath "Builds\Windows Client\OZO AD Lab\link"
            $null = New-Item -ItemType Junction -Path $Link -Target $Target
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LabResources").Status | Should -Be "Failed"
            (Get-Step $Run "LabResources").Message | Should -Match ([Regex]::Escape("'" + $Link + "' is a junction or symbolic link"))
            [System.IO.Directory]::Delete($Link)
        }
        It "regression: says why the evaluation ISOs were skipped when the lab folder was refused" {
            $null = Invoke-Run -Parameters $script:Parameters
            (Get-OZOTestState).Owners[$script:LabPath] = $script:CurrentSid
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "EvaluationISOs").Status | Should -Be "Skipped"
            (Get-Step $Run "EvaluationISOs").Message | Should -Match "fix the problem the LabResources step reports"
            (Get-Step $Run "EvaluationISOs").Message | Should -Not -Match "must be extracted first"
        }
        It "still says the release must be extracted first when its download was declined" {
            $script:Parameters.WhatIf = $true
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "EvaluationISOs").Message | Should -Match "must be extracted first"
        }
    }

    Describe "Download progress" {
        BeforeEach {
            $script:Parameters = New-OZOTestEnvironment -Mode Customization
        }
        It "regression: asks for a progress bar on every download in an interactive session" {
            $null = Invoke-Run -Parameters $script:Parameters
            Should -Invoke -CommandName Save-OZODownload -Times 6 -Exactly -ParameterFilter { $ShowProgress -eq $true -and -not [String]::IsNullOrEmpty($Activity) }
        }
        It "regression: never asks for a progress bar under -NonInteractive" {
            (Get-OZOTestState).CommandLineArgs = [String[]]@("pwsh.dll", "-NonInteractive", "-File", "script.ps1")
            $null = Invoke-Run -Parameters $script:Parameters
            Should -Invoke -CommandName Save-OZODownload -Times 6 -Exactly -ParameterFilter { $ShowProgress -eq $false }
        }
        It "doesn't log the progress" {
            $null = Invoke-Run -Parameters $script:Parameters
            ((Get-OZOTestLogMessage) -join " ") | Should -Not -Match " MB"
        }
    }

    Describe "Downloads through Save-OZODownload (1.0.1)" {
        BeforeEach {
            $script:Parameters = New-OZOTestEnvironment -Mode Customization
        }
        It "sends this script's User-Agent, with its version, on every download" {
            $null = Invoke-Run -Parameters $script:Parameters
            Should -Invoke -CommandName Save-OZODownload -Times 6 -Exactly -ParameterFilter { $UserAgent -eq "ozo-lab-implement-prerequisites/1.0.3" }
        }
        It "security: downloads only into its admin-only temporary folder or the lab folder's ISO folder, never into a Downloads folder (consolidation rule L4)" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Temp = (Get-OZOTestState).Temp + "\ozo-lab-*"
            $Iso = $script:Parameters.LabPath + "\ISO\*"
            Should -Invoke -CommandName Save-OZODownload -Times 6 -Exactly
            Should -Invoke -CommandName Save-OZODownload -Times 0 -Exactly -ParameterFilter { $OutFile -notlike $Temp -and $OutFile -notlike $Iso }
            Should -Invoke -CommandName Save-OZODownload -Times 0 -Exactly -ParameterFilter { $OutFile -like "*\Downloads\*" }
        }
    }

    Describe "Evaluation ISOs" {
        BeforeEach {
            $script:Parameters = New-OZOTestEnvironment -Mode Customization
            $script:IsoDir = Join-Path -Path $script:Parameters.LabPath -ChildPath "ISO"
        }
        It "downloads each ISO into the lab's ISO folder and checks the hash where one is given" {
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "EvaluationISOs").Status | Should -Be "Changed"
            Test-Path -LiteralPath (Join-Path -Path $script:IsoDir -ChildPath "client-evaluation.iso") | Should -BeTrue
            Test-Path -LiteralPath (Join-Path -Path $script:IsoDir -ChildPath "server-evaluation.iso") | Should -BeTrue
        }
        It "doesn't download an ISO that is already there" {
            $null = Invoke-Run -Parameters $script:Parameters
            (Get-OZOTestState).Acl = (New-OZOTestAdminOnlyAcl)
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "EvaluationISOs").Status | Should -Be "Satisfied"
            Should -Invoke -CommandName Save-OZODownload -Times 1 -Exactly -ParameterFilter { $Uri -eq "https://iso.invalid/client" }
        }
        It "regression: deletes a download whose hash doesn't match and leaves no partial file" {
            $script:Parameters.EvaluationISOs["server-evaluation.iso"].Sha256 = ("0" * 64)
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "EvaluationISOs").Status | Should -Be "Failed"
            (Get-Step $Run "EvaluationISOs").Message | Should -Match "SHA-256 hash is"
            Test-Path -LiteralPath (Join-Path -Path $script:IsoDir -ChildPath "server-evaluation.iso") | Should -BeFalse
            @(Get-ChildItem -LiteralPath $script:IsoDir -Filter "*.partial").Count | Should -Be 0
            Test-Path -LiteralPath (Join-Path -Path $script:IsoDir -ChildPath "client-evaluation.iso") | Should -BeTrue
        }
        It "regression: never keeps an interrupted download as a complete ISO" {
            (Get-OZOTestState).FailDownloads.Add("https://iso.invalid/client")
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "EvaluationISOs").Status | Should -Be "Failed"
            Test-Path -LiteralPath (Join-Path -Path $script:IsoDir -ChildPath "client-evaluation.iso") | Should -BeFalse
            @(Get-ChildItem -LiteralPath $script:IsoDir -Filter "*.partial").Count | Should -Be 0
            $Run.ExitCode | Should -Be 1
        }
        It "regression: fails, and keeps the file, when an ISO already there doesn't match its pinned hash (PaulBlart L4)" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Existing = Join-Path -Path $script:IsoDir -ChildPath "server-evaluation.iso"
            Set-Content -LiteralPath $Existing -Value "tampered" -NoNewline
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "EvaluationISOs").Status | Should -Be "Failed"
            (Get-Step $Run "EvaluationISOs").Message | Should -Match "server-evaluation\.iso: the existing file has the SHA-256 hash"
            Get-Content -LiteralPath $Existing -Raw | Should -Be "tampered"
            # Only the first run downloaded it; the second neither downloaded nor deleted it
            Should -Invoke -CommandName Save-OZODownload -Times 1 -Exactly -ParameterFilter { $Uri -eq "https://iso.invalid/server" }
        }
        It "accepts an ISO already there that matches its pinned hash, without downloading it" {
            $null = Invoke-Run -Parameters $script:Parameters
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "EvaluationISOs").Status | Should -Be "Satisfied"
            Should -Invoke -CommandName Save-OZODownload -Times 1 -Exactly -ParameterFilter { $Uri -eq "https://iso.invalid/server" }
        }
        It "regression: fails the step, and still writes the summary, when an ISO already there can't be read (Commela)" {
            $null = Invoke-Run -Parameters $script:Parameters
            Mock -CommandName Get-FileHash -MockWith { throw "Injected sharing violation" } -ParameterFilter { $LiteralPath -like "*server-evaluation.iso" }
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "EvaluationISOs").Status | Should -Be "Failed"
            (Get-Step $Run "EvaluationISOs").Message | Should -Match "server-evaluation\.iso: unable to check the SHA-256 hash of the existing file \(Injected sharing violation\)"
            (Get-Step $Run "Summary").Status | Should -Be "Failed"
            Test-Path -LiteralPath (Join-Path -Path $script:IsoDir -ChildPath "server-evaluation.iso") | Should -BeTrue
            $Run.ExitCode | Should -Be 1
        }
        It "regression: fails, and doesn't move the download inside it, when a folder has the ISO's name" {
            # Run once to create the lab folder, then put a folder where the client ISO goes
            $script:Parameters.EvaluationISOs.Remove("client-evaluation.iso")
            $null = Invoke-Run -Parameters $script:Parameters
            $script:Parameters.EvaluationISOs["client-evaluation.iso"] = "https://iso.invalid/client"
            $Folder = Join-Path -Path $script:IsoDir -ChildPath "client-evaluation.iso"
            $null = New-Item -ItemType Directory -Path $Folder
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "EvaluationISOs").Status | Should -Be "Failed"
            (Get-Step $Run "EvaluationISOs").Message | Should -Match "client-evaluation\.iso: "
            @(Get-ChildItem -LiteralPath $Folder -Force).Count | Should -Be 0
            @(Get-ChildItem -LiteralPath $script:IsoDir -Filter "*.partial").Count | Should -Be 0
            $Run.ExitCode | Should -Be 1
        }
        It "logs the hash check and the match of each ISO with a hash, downloaded and then existing" {
            ForEach ($Kind in @("downloaded", "existing")) {
                # The log keeps every run's messages, so read only this run's
                $Before = @(Get-OZOTestLogMessage -Level Information).Count
                $null = Invoke-Run -Parameters $script:Parameters
                $Messages = @(Get-OZOTestLogMessage -Level Information | Select-Object -Skip $Before | Where-Object { $_ -like "*SHA-256*" })
                $Expected = @(ForEach ($Name in @("server-evaluation.iso", "almalinux.iso", "debian.iso")) {
                    ("Checking the SHA-256 hash of the " + $Kind + " " + $Name + " (1 KB).")
                    ("The SHA-256 hash of " + $Name + " matches.")
                })
                $Messages | Should -Be $Expected
            }
        }
        It "logs the hash check but no match when the hash of a <Kind> ISO doesn't match" -ForEach @(
            @{ Kind = "downloaded" }
            @{ Kind = "existing" }
        ) {
            # For an existing ISO, run once with the right hash to download it
            If ($Kind -eq "existing") { $null = Invoke-Run -Parameters $script:Parameters }
            $Before = @(Get-OZOTestLogMessage -Level Information).Count
            $script:Parameters.EvaluationISOs["server-evaluation.iso"].Sha256 = ("0" * 64)
            $null = Invoke-Run -Parameters $script:Parameters
            @(Get-OZOTestLogMessage -Level Information | Select-Object -Skip $Before | Where-Object { $_ -like "*SHA-256*server-evaluation.iso*" -and $_ -notlike "Problems*" -and $_ -notlike "EvaluationISOs*" }) | Should -Be @("Checking the SHA-256 hash of the " + $Kind + " server-evaluation.iso (1 KB).")
        }
        It "fails for an entry without a URI" {
            $script:Parameters.EvaluationISOs["broken.iso"] = @{ Sha256 = "AB" }
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "EvaluationISOs").Message | Should -Match "broken.iso: no URI"
        }
    }

    Describe "Linux ISOs" {
        BeforeEach {
            $script:Parameters = New-OZOTestEnvironment -Mode Customization
            $script:IsoDir = Join-Path -Path $script:Parameters.LabPath -ChildPath "ISO"
            $script:Alma = Join-Path -Path $script:IsoDir -ChildPath "almalinux.iso"
        }
        It "downloads both into the lab's ISO folder, in their own step, from the first address only" {
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LinuxISOs").Status | Should -Be "Changed"
            (Get-Step $Run "LinuxISOs").Message | Should -Be "Downloaded almalinux.iso, debian.iso."
            (Get-Step $Run "EvaluationISOs").Message | Should -Be "Downloaded client-evaluation.iso, server-evaluation.iso."
            Get-Content -LiteralPath $script:Alma -Raw | Should -Be "https://iso.invalid/alma"
            Get-Content -LiteralPath (Join-Path -Path $script:IsoDir -ChildPath "debian.iso") -Raw | Should -Be "https://iso.invalid/debian"
            Should -Invoke -CommandName Save-OZODownload -Times 0 -Exactly -ParameterFilter { $Uri -eq "https://archive.invalid/alma" }
            $Again = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Again "LinuxISOs").Status | Should -Be "Satisfied"
            (Get-Step $Again "LinuxISOs").Message | Should -Be ("The Linux ISOs are in '" + $script:IsoDir + "'.")
        }
        It "tries the next address, with a warning, when the first fails because of <Case>" -ForEach @(
            @{ Case = "a failed download"; Wrong = $false }
            @{ Case = "the wrong hash"; Wrong = $true }
        ) {
            # The fake download's content is its address, so pinning the archive's hash makes the first address's content wrong
            $script:Parameters.LinuxISOs["almalinux.iso"].Sha256 = (Get-OZOTestContentHash -Content "https://archive.invalid/alma")
            If ($Wrong -eq $false) { (Get-OZOTestState).FailDownloads.Add("https://iso.invalid/alma") }
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LinuxISOs").Status | Should -Be "Changed"
            Get-Content -LiteralPath $script:Alma -Raw | Should -Be "https://archive.invalid/alma"
            Should -Invoke -CommandName Save-OZODownload -Times 1 -Exactly -ParameterFilter { $Uri -eq "https://iso.invalid/alma" }
            @(Get-OZOTestLogMessage -Level Warning | Where-Object { $_ -like "Unable to download almalinux.iso from 'https://iso.invalid/alma' (*); trying the next address." }).Count | Should -Be 1
            @(Get-ChildItem -LiteralPath $script:IsoDir -Filter "*.partial").Count | Should -Be 0
        }
        It "fails, naming every address, when none works, and still downloads the other ISO" {
            (Get-OZOTestState).FailDownloads.Add("https://iso.invalid/alma")
            (Get-OZOTestState).FailDownloads.Add("https://archive.invalid/alma")
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LinuxISOs").Status | Should -Be "Failed"
            (Get-Step $Run "LinuxISOs").Message | Should -Match ([Regex]::Escape("Problems with the Linux ISOs: almalinux.iso: 'https://iso.invalid/alma' (Injected download failure); 'https://archive.invalid/alma' (Injected download failure)."))
            @(Get-OZOTestLogMessage -Level Warning | Where-Object { $_ -like "*trying the next address*" }).Count | Should -Be 1
            Test-Path -LiteralPath $script:Alma | Should -BeFalse
            Test-Path -LiteralPath (Join-Path -Path $script:IsoDir -ChildPath "debian.iso") | Should -BeTrue
            (Get-Step $Run "EvaluationISOs").Status | Should -Be "Changed"
            $Run.ExitCode | Should -Be 1
        }
        It "regression: refuses a source with <Case>, without downloading it" -ForEach @(
            @{ Case = "no hash"; Source = @{ Uri = "https://iso.invalid/x" } }
            @{ Case = "a short hash"; Source = @{ Uri = "https://iso.invalid/x"; Sha256 = "AB" } }
            @{ Case = "a hash that is too long"; Source = @{ Uri = "https://iso.invalid/x"; Sha256 = ("A" * 65) } }
            @{ Case = "only a URI"; Source = "https://iso.invalid/x" }
        ) {
            $script:Parameters.LinuxISOs["x.iso"] = $Source
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LinuxISOs").Status | Should -Be "Failed"
            (Get-Step $Run "LinuxISOs").Message | Should -Match "x\.iso: no valid SHA-256 hash"
            Should -Invoke -CommandName Save-OZODownload -Times 0 -Exactly -ParameterFilter { $Uri -eq "https://iso.invalid/x" }
        }
        It "regression: fails, without accepting it, when an ISO already there has no hash to check it with" {
            $null = Invoke-Run -Parameters $script:Parameters
            $script:Parameters.LinuxISOs["almalinux.iso"] = "https://iso.invalid/alma"
            (Get-Step (Invoke-Run -Parameters $script:Parameters) "LinuxISOs").Status | Should -Be "Failed"
        }
        It "regression: fails, and keeps the file, when an ISO already there doesn't match its hash" {
            $null = Invoke-Run -Parameters $script:Parameters
            Set-Content -LiteralPath $script:Alma -Value "another version" -NoNewline
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LinuxISOs").Status | Should -Be "Failed"
            (Get-Step $Run "LinuxISOs").Message | Should -Match "almalinux\.iso: the existing file has the SHA-256 hash"
            Get-Content -LiteralPath $script:Alma -Raw | Should -Be "another version"
        }
        It "fails for an empty list of addresses" {
            $script:Parameters.LinuxISOs["almalinux.iso"].Uri = @()
            (Get-Step (Invoke-Run -Parameters $script:Parameters) "LinuxISOs").Message | Should -Match "almalinux\.iso: no URI"
        }
        It "downloads nothing, and is satisfied, when -LinuxISOs is empty" {
            $script:Parameters.LinuxISOs = @{}
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LinuxISOs").Status | Should -Be "Satisfied"
            Test-Path -LiteralPath $script:Alma | Should -BeFalse
        }
        It "declines with -WhatIf, naming the Linux ISOs" {
            $script:Parameters.LinuxISOs.Remove("almalinux.iso")
            $null = Invoke-Run -Parameters $script:Parameters
            $script:Parameters.LinuxISOs["almalinux.iso"] = @{ Uri = "https://iso.invalid/alma"; Sha256 = ("0" * 64) }
            $script:Parameters.WhatIf = $true
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "LinuxISOs").Status | Should -Be "Declined"
            (Get-Step $Run "LinuxISOs").Message | Should -Be ("Would download the Linux ISOs into '" + $script:IsoDir + "'.")
            Test-Path -LiteralPath $script:Alma | Should -BeFalse
        }
        It "is skipped when the lab folder isn't ready" {
            $script:Parameters.WhatIf = $true
            (Get-Step (Invoke-Run -Parameters $script:Parameters) "LinuxISOs").Status | Should -Be "Skipped"
        }
    }

    Describe "Custom ISOs (installation hand-over)" {
        It "fails when an ISO given with -CustomISOPaths is missing, and names it and how to get it" {
            $Parameters = New-OZOTestEnvironment -Mode Installation
            Remove-Item -LiteralPath $Parameters.CustomISOPaths[1]
            $Run = Invoke-Run -Parameters $Parameters
            (Get-Step $Run "CustomISOs").Status | Should -Be "Failed"
            (Get-Step $Run "CustomISOs").Message | Should -Match ([Regex]::Escape($Parameters.CustomISOPaths[1]))
            (Get-Step $Run "CustomISOs").Message | Should -Match "ozo-lab-customize-isos"
            (Get-Step $Run "CustomISOs").Message | Should -Not -Match ([Regex]::Escape($Parameters.CustomISOPaths[0]))
            (Get-Step $Run "Summary").Status | Should -Be "Failed"
            $Run.ExitCode | Should -Be 1
        }
        It "fails when a Linux ISO given with -CustomISOPaths is missing" {
            $Path = Join-Path -Path (Split-Path -Path (New-OZOTestEnvironment -Mode Installation).CustomISOPaths[0] -Parent) -ChildPath "OZO-Linux-Lab-Debian.iso"
            $Run = Invoke-Run -Parameters @{ Installation = $true; CustomISOPaths = $Path }
            (Get-Step $Run "CustomISOs").Status | Should -Be "Failed"
            (Get-Step $Run "CustomISOs").Message | Should -Match ([Regex]::Escape("Missing the custom ISOs " + $Path + "."))
            $Run.ExitCode | Should -Be 1
        }
        Context "with the default paths" {
            BeforeEach {
                # Point the profile at the TestDrive, so the default paths are there and not in the real Downloads folder
                $script:RealProfile = $Env:UserProfile
                $script:Parameters = New-OZOTestEnvironment -Mode Installation
                $Env:UserProfile = (Get-OZOTestState).Root
                $script:Downloads = Join-Path -Path (Get-OZOTestState).Root -ChildPath "Downloads"
                $null = New-Item -ItemType Directory -Path $script:Downloads
                ForEach ($Name in @("OZO-AD-Lab-Windows-Client.iso", "OZO-AD-Lab-Windows-Server.iso", "OZO-Linux-Lab-AlmaLinux.iso", "OZO-Linux-Lab-Debian.iso")) {
                    $null = New-Item -ItemType File -Path (Join-Path -Path $script:Downloads -ChildPath $Name)
                }
                # Get-ISOWarning function; returns the warnings about missing custom ISOs
                Function Get-ISOWarning {
                    Get-OZOTestLogMessage -Level Warning | Where-Object { $_ -like "*custom ISOs*" }
                }
            }
            AfterEach {
                $Env:UserProfile = $script:RealProfile
                # Remove a junction before Pester empties the TestDrive, which could follow it
                If ([IO.Directory]::Exists($script:Downloads) -eq $true -and ([IO.File]::GetAttributes($script:Downloads) -band [IO.FileAttributes]::ReparsePoint) -ne 0) { [IO.Directory]::Delete($script:Downloads) }
            }
            It "is satisfied, with no warning, when the running account's own Downloads folder is a junction to the four ISOs" {
                $Elsewhere = Join-Path -Path (Get-OZOTestState).Root -ChildPath "elsewhere"
                Move-Item -LiteralPath $script:Downloads -Destination $Elsewhere
                $null = New-Item -ItemType Junction -Path $script:Downloads -Value $Elsewhere
                $Run = Invoke-Run -Parameters @{ Installation = $true }
                (Get-Step $Run "CustomISOs").Message | Should -Be "The custom ISOs are present."
                @(Get-ISOWarning).Count | Should -Be 0
                $Run.ExitCode | Should -Be 0
            }
            It "is satisfied, with no warning, when all four ISOs are there" {
                $Run = Invoke-Run -Parameters @{ Installation = $true }
                (Get-Step $Run "CustomISOs").Status | Should -Be "Satisfied"
                (Get-Step $Run "CustomISOs").Message | Should -Be "The custom ISOs are present."
                @(Get-ISOWarning).Count | Should -Be 0
                (Get-Step $Run "Summary").Message | Should -BeLike "All prerequisites are satisfied. Next, create the lab VMs: *"
                $Run.ExitCode | Should -Be 0
            }
            It "only warns, naming the ISO and its lab, when <File> is missing" -ForEach @(
                @{ File = "OZO-AD-Lab-Windows-Client.iso"; Lab = "Active Directory lab" }
                @{ File = "OZO-AD-Lab-Windows-Server.iso"; Lab = "Active Directory lab" }
                @{ File = "OZO-Linux-Lab-AlmaLinux.iso"; Lab = "Linux lab" }
                @{ File = "OZO-Linux-Lab-Debian.iso"; Lab = "Linux lab" }
            ) {
                # The key is File, because the BeforeEach loop sets $Name
                $Path = Join-Path -Path $script:Downloads -ChildPath $File
                Remove-Item -LiteralPath $Path
                $Run = Invoke-Run -Parameters @{ Installation = $true }
                (Get-Step $Run "CustomISOs").Status | Should -Be "Satisfied"
                (Get-Step $Run "CustomISOs").Message | Should -Be ("Custom ISOs are missing for the " + $Lab + ". You need only the ISOs for the lab you're building.")
                $Warnings = @(Get-ISOWarning)
                $Warnings.Count | Should -Be 1
                $Warnings[0] | Should -BeLike ("Missing custom ISOs for the " + $Lab + ": " + $Path + ". *")
                $Warnings[0] | Should -Match "ozo-lab-customize-isos makes them"
                $Run.ExitCode | Should -Be 0
            }
            It "only warns, and says to make the ISOs first, when <Case>" -ForEach @(
                @{ Case = "only the Linux ISOs are there"; Missing = @("OZO-AD-Lab-Windows-Client.iso", "OZO-AD-Lab-Windows-Server.iso"); Ad = $true; Linux = $false; Labs = "the Active Directory lab" }
                @{ Case = "only the Active Directory ISOs are there"; Missing = @("OZO-Linux-Lab-AlmaLinux.iso", "OZO-Linux-Lab-Debian.iso"); Ad = $false; Linux = $true; Labs = "the Linux lab" }
                @{ Case = "all four are missing"; Missing = @("OZO-AD-Lab-Windows-Client.iso", "OZO-AD-Lab-Windows-Server.iso", "OZO-Linux-Lab-AlmaLinux.iso", "OZO-Linux-Lab-Debian.iso"); Ad = $true; Linux = $true; Labs = "the Active Directory lab and the Linux lab" }
            ) {
                ForEach ($Name in $Missing) { Remove-Item -LiteralPath (Join-Path -Path $script:Downloads -ChildPath $Name) }
                $Run = Invoke-Run -Parameters @{ Installation = $true }
                (Get-Step $Run "CustomISOs").Status | Should -Be "Satisfied"
                # One warning lists each missing ISO under its lab, and no lab whose ISOs are there
                $Warnings = @(Get-ISOWarning)
                $Warnings.Count | Should -Be 1
                $Windows = Join-Path -Path $script:Downloads -ChildPath "OZO-AD-Lab-Windows-"
                $LinuxStart = Join-Path -Path $script:Downloads -ChildPath "OZO-Linux-Lab-"
                $Warnings[0].Contains("for the Active Directory lab: " + $Windows + "Client.iso and " + $Windows + "Server.iso") | Should -Be $Ad
                $Warnings[0].Contains("for the Linux lab: " + $LinuxStart + "AlmaLinux.iso and " + $LinuxStart + "Debian.iso") | Should -Be $Linux
                $Warnings[0].Contains("Active Directory") | Should -Be $Ad
                $Warnings[0].Contains("Linux") | Should -Be $Linux
                # The summary puts the missing ISOs before the VMs
                (Get-Step $Run "Summary").Status | Should -Be "Satisfied"
                (Get-Step $Run "Summary").Message | Should -BeLike ("All prerequisites are satisfied, but custom ISOs are missing for " + $Labs + ". Next, * ozo-lab-customize-isos *, then create the lab VMs: *")
                $Run.ExitCode | Should -Be 0
            }
            It "looks only at the given ISOs when -CustomISOPaths is given" {
                ForEach ($Name in @("OZO-AD-Lab-Windows-Client.iso", "OZO-Linux-Lab-Debian.iso")) { Remove-Item -LiteralPath (Join-Path -Path $script:Downloads -ChildPath $Name) }
                $Run = Invoke-Run -Parameters $script:Parameters
                (Get-Step $Run "CustomISOs").Status | Should -Be "Satisfied"
                @(Get-ISOWarning).Count | Should -Be 0
                (Get-Step $Run "Summary").Message | Should -BeLike "All prerequisites are satisfied. Next, create the lab VMs: *"
            }
        }
        Context "in another desktop account's Downloads folder" {
            BeforeEach {
                # Two profiles on the TestDrive: the running account's, with no Downloads folder, and the desktop account's, with all four ISOs
                $script:RealProfile = $Env:UserProfile
                $null = New-OZOTestEnvironment -Mode Installation
                $Current = [Security.Principal.WindowsIdentity]::GetCurrent()
                $script:CurrentSid = $Current.User.Value
                $script:OtherSid = ($Current.User.AccountDomainSid.Value + "-500")
                If ($script:OtherSid -eq $script:CurrentSid) { $script:OtherSid = ($Current.User.AccountDomainSid.Value + "-503") }
                $script:OtherName = (New-Object -TypeName Security.Principal.SecurityIdentifier -ArgumentList $script:OtherSid).Translate([Security.Principal.NTAccount]).Value
                $script:OwnDownloads = Join-Path -Path (Get-OZOTestState).Root -ChildPath "admin\Downloads"
                $script:Downloads = Join-Path -Path (Get-OZOTestState).Root -ChildPath "desktop\Downloads"
                $script:Elsewhere = Join-Path -Path (Get-OZOTestState).Root -ChildPath "elsewhere"
                ForEach ($Folder in @($script:OwnDownloads, $script:Downloads, $script:Elsewhere)) { $null = New-Item -ItemType Directory -Path $Folder }
                ForEach ($IsoName in @("OZO-AD-Lab-Windows-Client.iso", "OZO-AD-Lab-Windows-Server.iso", "OZO-Linux-Lab-AlmaLinux.iso", "OZO-Linux-Lab-Debian.iso")) {
                    $null = New-Item -ItemType File -Path (Join-Path -Path $script:Downloads -ChildPath $IsoName)
                }
                $Env:UserProfile = Split-Path -Path $script:OwnDownloads -Parent
                (Get-OZOTestState).DesktopSid = $script:OtherSid
                (Get-OZOTestState).Profiles[$script:OtherSid] = Split-Path -Path $script:Downloads -Parent
                # The running account is already a member, so the LocalGroup step doesn't ask
                (Get-OZOTestState).GroupMembers.Add($script:CurrentSid)
                $script:Explorers = @(ForEach ($Sid in @($script:CurrentSid, $script:OtherSid)) { [PSCustomObject]@{ Name = "explorer.exe"; ExecutablePath = (Join-Path -Path $Env:SystemRoot -ChildPath "explorer.exe"); OwnerSid = $Sid } })
                # Get-AllWarning function; returns every warning as one string
                Function Get-AllWarning {
                    (Get-OZOTestLogMessage -Level Warning) -join "`n"
                }
            }
            AfterEach {
                $Env:UserProfile = $script:RealProfile
                # Remove a junction before Pester empties the TestDrive, which could follow it
                If ([IO.Directory]::Exists($script:Downloads) -eq $true -and ([IO.File]::GetAttributes($script:Downloads) -band [IO.FileAttributes]::ReparsePoint) -ne 0) { [IO.Directory]::Delete($script:Downloads) }
            }
            It "finds all four ISOs there, not in the running account's<Case>" -ForEach @(
                @{ Case = ""; Extra = @{} }
                @{ Case = ", and the same with -WhatIf"; Extra = @{ WhatIf = $true } }
            ) {
                $Run = Invoke-Run -Parameters (@{ Installation = $true } + $Extra)
                (Get-Step $Run "CustomISOs").Status | Should -Be "Satisfied"
                (Get-Step $Run "CustomISOs").Message | Should -Be "The custom ISOs are present."
                Get-AllWarning | Should -BeNullOrEmpty
                ((Get-OZOTestLogMessage -Level Information) -join " ") | Should -Match ([Regex]::Escape("Looking for the custom ISOs in '" + $script:Downloads + "', the Downloads folder of " + $script:OtherName))
            }
            It "only warns, with the desktop account's path and folder, when only a folder has an ISO's name" {
                $Path = Join-Path -Path $script:Downloads -ChildPath "OZO-Linux-Lab-Debian.iso"
                Remove-Item -LiteralPath $Path
                $null = New-Item -ItemType Directory -Path $Path
                $Run = Invoke-Run -Parameters @{ Installation = $true }
                (Get-Step $Run "CustomISOs").Status | Should -Be "Satisfied"
                Get-AllWarning | Should -BeLike ("Missing custom ISOs for the Linux lab: " + $Path + ". *")
                (Get-Step $Run "Summary").Message | Should -Match ([Regex]::Escape("put them in the Downloads folder of " + $script:OtherName + ", then create the lab VMs"))
                $Run.ExitCode | Should -Be 0
            }
            It "security: doesn't look in a Downloads folder that is a link, although the ISOs are behind it" {
                # The default mock answers for real; the other counts calls on the desktop account's folder
                Mock -CommandName Test-Path -MockWith { [IO.File]::Exists("$LiteralPath") -or ("$PathType" -ne "Leaf" -and [IO.Directory]::Exists("$LiteralPath")) }
                Mock -CommandName Test-Path -MockWith { $true } -ParameterFilter { ("" + $PesterBoundParameters["LiteralPath"] + $PesterBoundParameters["Path"]) -like "*\desktop\*" }
                Move-Item -Path (Join-Path -Path $script:Downloads -ChildPath "*") -Destination $script:Elsewhere
                [IO.Directory]::Delete($script:Downloads)
                $null = New-Item -ItemType Junction -Path $script:Downloads -Value $script:Elsewhere
                $Run = Invoke-Run -Parameters @{ Installation = $true }
                (Get-Step $Run "CustomISOs").Status | Should -Be "Satisfied"
                (Get-Step $Run "CustomISOs").Message | Should -BeLike "The custom ISOs weren't checked, *"
                Get-AllWarning | Should -BeLike ("Unable to check for the custom ISOs: '" + $script:Downloads + "', the Downloads folder of " + $script:OtherName + ", who is signed in to this desktop, is a link. * -CustomISOPaths.")
                Should -Invoke -CommandName Test-Path -Times 0 -Exactly -ParameterFilter { ("" + $PesterBoundParameters["LiteralPath"] + $PesterBoundParameters["Path"]) -like "*\desktop\*" }
                $Run.ExitCode | Should -Be 0
            }
            It "only warns, and doesn't guess, when <Case>" -ForEach @(
                @{ Case = "File Explorer runs as two accounts and -Member is given"; Setup = { (Get-OZOTestState).Explorers = $script:Explorers; $script:Extra.Member = $script:CurrentSid }; Reason = "File Explorer runs as more than one account" }
                @{ Case = "File Explorer isn't running"; Setup = { (Get-OZOTestState).ExplorerMissing = $true }; Reason = "the script can't tell which account is signed in to the desktop" }
                @{ Case = "the desktop account has no profile"; Setup = { (Get-OZOTestState).Profiles.Clear() }; Reason = "the script can't find the profile or the Downloads folder of " }
                @{ Case = "the profile lookup fails"; Setup = { Mock -CommandName Get-CimInstance -ModuleName OZO -MockWith { throw "Injected CIM failure" } -ParameterFilter { $ClassName -eq "Win32_UserProfile" } }; Reason = "the script can't find the profile or the Downloads folder of " }
                @{ Case = "the desktop account has no Downloads folder"; Setup = { Remove-Item -LiteralPath $script:Downloads -Recurse }; Reason = "the script can't find the profile or the Downloads folder of " }
                @{ Case = "the Downloads folder can't be checked for a link (1.0.1)"; Setup = { Mock -CommandName Get-OZOUserDownloadsPath -MockWith { throw (New-Object -TypeName System.Management.Automation.ErrorRecord -ArgumentList (New-Object -TypeName System.IO.IOException -ArgumentList "Injected"), "OZODownloadsPathUnchecked", ([System.Management.Automation.ErrorCategory]::ReadError), (Join-Path -Path (Get-OZOTestState).Root -ChildPath "desktop\Downloads")) } }; Reason = "\desktop\Downloads', the Downloads folder of * who is signed in to this desktop, can't be checked for a link." }
            ) {
                # The running account's Downloads folder has no ISOs, so a guess would warn about missing ones
                $script:Extra = @{ Installation = $true }
                . $Setup
                $Run = Invoke-Run -Parameters $script:Extra
                (Get-Step $Run "CustomISOs").Status | Should -Be "Satisfied"
                (Get-Step $Run "CustomISOs").Message | Should -Be "The custom ISOs weren't checked, because the script can't tell which Downloads folder they're in or can't use it. You need only the ISOs for the lab you're building."
                Get-AllWarning | Should -BeLike ("Unable to check for the custom ISOs: *" + $Reason + "*")
                Get-AllWarning | Should -Not -Match "Missing custom ISOs"
                (Get-Step $Run "Summary").Message | Should -BeLike "All prerequisites are satisfied, but the script couldn't check for the custom ISOs. Next, make sure you have the custom ISOs *, then create the lab VMs: *"
                $Run.ExitCode | Should -Be 0
            }
            It "looks in the desktop account's folder with -Member too" {
                $Run = Invoke-Run -Parameters @{ Installation = $true; Member = $script:CurrentSid }
                (Get-Step $Run "CustomISOs").Message | Should -Be "The custom ISOs are present."
                ((Get-OZOTestLogMessage -Level Information) -join " ") | Should -Match ([Regex]::Escape($script:Downloads))
            }
            It "checks the given paths as before, with no lookup, when -CustomISOPaths and -Member are given" {
                $Path = Join-Path -Path $script:Elsewhere -ChildPath "given.iso"
                $null = New-Item -ItemType File -Path $Path
                (Get-OZOTestState).Explorers = $script:Explorers
                $Run = Invoke-Run -Parameters @{ Installation = $true; CustomISOPaths = $Path; Member = $script:CurrentSid }
                (Get-Step $Run "CustomISOs").Message | Should -Be "The custom ISOs are present."
                Get-AllWarning | Should -BeNullOrEmpty
                Should -Invoke -CommandName Get-CimInstance -ModuleName OZO -Times 0 -Exactly -ParameterFilter { $ClassName -eq "Win32_Process" -or $ClassName -eq "Win32_UserProfile" }
            }
        }
    }

    Describe "Network" {
        BeforeEach {
            $script:Parameters = New-OZOTestEnvironment -Mode Installation
        }
        It "fails when the hypervisor isn't running although Hyper-V is enabled" {
            (Get-OZOTestState).HypervisorPresent = $false
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "Network").Message | Should -Match "hypervisor isn't running"
            Should -Invoke -CommandName Get-VMSwitch -Times 0 -Exactly
        }
        It "fails when vmms is <_>" -ForEach @("Stopped", "StartPending") {
            (Get-OZOTestState).VmmsStatus = $_
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "Network").Status | Should -Be "Failed"
            (Get-Step $Run "Network").Message | Should -Match "vmms"
            Should -Invoke -CommandName New-VMSwitch -Times 0 -Exactly
        }
        It "fails when vmms doesn't exist" {
            Mock -CommandName Get-Service -MockWith { Write-Error -Message "Cannot find any service with service name 'vmms'." } -ParameterFilter { $Name -eq "vmms" }
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "Network").Message | Should -Match "Cannot find any service"
        }
        It "row <Row>: <Case>" -ForEach @(
            @{ Row = 1; Case = "nothing exists: creates OZO Lab NAT, its address and NAT"; Switches = @(); Nats = @(); Addresses = @(); Bound = $null; Status = "Changed"; NewSwitch = "OZO Lab NAT"; NewNat = "OZO Lab NAT"; NewIP = 1; Pattern = "created the switch 'OZO Lab NAT'" }
            @{ Row = 2; Case = "OZO Lab NAT complete: changes nothing"; Switches = @("OZO Lab NAT"); Nats = @(,@("OZO Lab NAT", "172.16.1.0/24")); Addresses = @(21); Bound = $null; Status = "Satisfied"; NewSwitch = $null; NewNat = $null; NewIP = 0; Pattern = "are in place" }
            @{ Row = 3; Case = "only the legacy switch and NAT: uses them, changes nothing"; Switches = @("OZO AD Lab NAT"); Nats = @(,@("OZO AD Lab NAT", "172.16.1.0/24")); Addresses = @(21); Bound = $null; Status = "Satisfied"; NewSwitch = $null; NewNat = $null; NewIP = 0; Pattern = "switch 'OZO AD Lab NAT'" }
            @{ Row = 4; Case = "both switches: stops and asks for -InternalSwitchName"; Switches = @("OZO Lab NAT", "OZO AD Lab NAT"); Nats = @(); Addresses = @(); Bound = $null; Status = "Failed"; NewSwitch = $null; NewNat = $null; NewIP = 0; Pattern = "Choose one with -InternalSwitchName" }
            @{ Row = 5; Case = "both switches with an explicit legacy name: uses it"; Switches = @("OZO Lab NAT", "OZO AD Lab NAT"); Nats = @(,@("OZO AD Lab NAT", "172.16.1.0/24")); Addresses = @(22); Bound = "OZO AD Lab NAT"; Status = "Satisfied"; NewSwitch = $null; NewNat = $null; NewIP = 0; Pattern = "switch 'OZO AD Lab NAT'" }
            @{ Row = 6; Case = "an explicit new name while the legacy switch exists: creates it, no fallback"; Switches = @("OZO AD Lab NAT"); Nats = @(); Addresses = @(); Bound = "Lab Two"; Status = "Changed"; NewSwitch = "Lab Two"; NewNat = "Lab Two"; NewIP = 1; Pattern = "created the switch 'Lab Two'" }
            @{ Row = 7; Case = "regression: the switch exists without the host address: sets it"; Switches = @("OZO Lab NAT"); Nats = @(,@("OZO Lab NAT", "172.16.1.0/24")); Addresses = @(); Bound = $null; Status = "Changed"; NewSwitch = $null; NewNat = $null; NewIP = 1; Pattern = "set 172.16.1.1/24" }
            @{ Row = 8; Case = "a NAT with another name already covers the prefix: reuses it"; Switches = @("OZO Lab NAT"); Nats = @(,@("Somebody's NAT", "172.16.1.0/24")); Addresses = @(21); Bound = $null; Status = "Satisfied"; NewSwitch = $null; NewNat = $null; NewIP = 0; Pattern = "NAT 'Somebody's NAT'" }
            @{ Row = 9; Case = "a NAT named after the switch has another prefix: fails"; Switches = @("OZO Lab NAT"); Nats = @(,@("OZO Lab NAT", "10.0.0.0/24")); Addresses = @(21); Bound = $null; Status = "Failed"; NewSwitch = $null; NewNat = $null; NewIP = 0; Pattern = "exists with the prefix 10.0.0.0/24" }
            @{ Row = 10; Case = "only the legacy switch, no NAT: creates the NAT with the legacy name"; Switches = @("OZO AD Lab NAT"); Nats = @(); Addresses = @(21); Bound = $null; Status = "Changed"; NewSwitch = $null; NewNat = "OZO AD Lab NAT"; NewIP = 0; Pattern = "created the NAT 'OZO AD Lab NAT'" }
            @{ Row = 11; Case = "OZO Lab NAT switch with the legacy NAT: reuses the NAT by prefix"; Switches = @("OZO Lab NAT"); Nats = @(,@("OZO AD Lab NAT", "172.16.1.0/24")); Addresses = @(21); Bound = $null; Status = "Satisfied"; NewSwitch = $null; NewNat = $null; NewIP = 0; Pattern = "NAT 'OZO AD Lab NAT'" }
            @{ Row = 12; Case = "the address is on another adapter: fails"; Switches = @("OZO Lab NAT"); Nats = @(,@("OZO Lab NAT", "172.16.1.0/24")); Addresses = @(99); Bound = $null; Status = "Failed"; NewSwitch = $null; NewNat = $null; NewIP = 0; Pattern = "already used by another adapter" }
        ) {
            $State = Get-OZOTestState
            $State.Switches.Clear(); $State.Adapters.Clear(); $State.Nats.Clear(); $State.Addresses.Clear()
            [Int32] $Index = 21
            ForEach ($SwitchName in $Switches) {
                $State.Switches.Add([PSCustomObject]@{ Name = $SwitchName; SwitchType = "Internal" })
                $State.Adapters.Add([PSCustomObject]@{ Name = ("vEthernet (" + $SwitchName + ")"); ifIndex = $Index })
                $Index++
            }
            ForEach ($Nat in $Nats) { $State.Nats.Add([PSCustomObject]@{ Name = $Nat[0]; InternalIPInterfaceAddressPrefix = $Nat[1] }) }
            ForEach ($AddressIndex in $Addresses) { $State.Addresses.Add([PSCustomObject]@{ IPAddress = "172.16.1.1"; InterfaceIndex = $AddressIndex; PrefixLength = 24 }) }
            # Determine if a switch name is given
            If ($null -ne $Bound) { $script:Parameters.InternalSwitchName = $Bound }
            $Run = Invoke-Run -Parameters $script:Parameters
            $Network = Get-Step $Run "Network"
            $Network.Status | Should -Be $Status
            $Network.Message + " " + ((Get-OZOTestLogMessage) -join " ") | Should -Match ([Regex]::Escape($Pattern))
            # Determine if a switch should be created
            If ($null -eq $NewSwitch) {
                Should -Invoke -CommandName New-VMSwitch -Times 0 -Exactly
            } Else {
                Should -Invoke -CommandName New-VMSwitch -Times 1 -Exactly -ParameterFilter { $Name -eq $NewSwitch -and "$SwitchType" -eq "Internal" }
            }
            # Determine if a NAT should be created
            If ($null -eq $NewNat) {
                Should -Invoke -CommandName New-NetNat -Times 0 -Exactly
            } Else {
                Should -Invoke -CommandName New-NetNat -Times 1 -Exactly -ParameterFilter { $Name -eq $NewNat -and $InternalIPInterfaceAddressPrefix -eq "172.16.1.0/24" }
            }
            Should -Invoke -CommandName New-NetIPAddress -Times $NewIP -Exactly
        }
        It "accepts the old -HyperVSwitch name as an alias" {
            (Get-OZOTestState).Switches.Add([PSCustomObject]@{ Name = "OZO AD Lab NAT"; SwitchType = "Internal" })
            $script:Parameters.HyperVSwitch = "OZO Lab NAT"
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "Network").Status | Should -Be "Satisfied"
        }
        It "fails when the chosen switch isn't internal" {
            (Get-OZOTestState).Switches.Clear()
            (Get-OZOTestState).Switches.Add([PSCustomObject]@{ Name = "OZO Lab NAT"; SwitchType = "External" })
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "Network").Message | Should -Match "is External, not Internal"
        }
        It "fails when the host address has the wrong prefix length" {
            (Get-OZOTestState).Addresses.Clear()
            (Get-OZOTestState).Addresses.Add([PSCustomObject]@{ IPAddress = "172.16.1.1"; InterfaceIndex = 21; PrefixLength = 16 })
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "Network").Message | Should -Match "prefix length 16, not 24"
        }
        It "names the other NATs when creating the NAT fails" {
            (Get-OZOTestState).Nats.Clear()
            (Get-OZOTestState).Nats.Add([PSCustomObject]@{ Name = "Docker NAT"; InternalIPInterfaceAddressPrefix = "10.1.0.0/16" })
            Mock -CommandName New-NetNat -MockWith { Write-Error -Message "Injected NAT failure" }
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "Network").Message | Should -Match ([Regex]::Escape("Other NATs on this host: Docker NAT (10.1.0.0/16)"))
        }
        It "declines everything with -WhatIf on an empty host" {
            (Get-OZOTestState).Switches.Clear(); (Get-OZOTestState).Nats.Clear(); (Get-OZOTestState).Addresses.Clear()
            $script:Parameters.WhatIf = $true
            $Run = Invoke-Run -Parameters $script:Parameters
            (Get-Step $Run "Network").Status | Should -Be "Declined"
            ForEach ($Command in @("New-VMSwitch", "New-NetIPAddress", "New-NetNat")) { Should -Invoke -CommandName $Command -Times 0 -Exactly }
            $Run.ExitCode | Should -Be 0
        }
    }
}

Describe "OZOLabPrerequisites static methods" {
    BeforeAll {
        # Load the class by dot-sourcing; this file runs the script for real only in the Describe block above, so the class is loaded once here
        $script:Class = & {
            . $script:ScriptUnderTest -Installation
            [OZOLabPrerequisites]
        }
    }
    Describe "ResolveNetwork" {
        It "uses the default name when no switch exists" {
            $Plan = $script:Class::ResolveNetwork("", @(), @(), "172.16.1.0/24", "OZO Lab NAT", "OZO AD Lab NAT")
            $Plan.SwitchName | Should -Be "OZO Lab NAT"
            $Plan.SwitchExists | Should -BeFalse
            $Plan.NatName | Should -Be "OZO Lab NAT"
            $Plan.Error | Should -BeNullOrEmpty
        }
        It "treats a switch name as exact, not a wildcard" {
            $Plan = $script:Class::ResolveNetwork("OZO*", @([PSCustomObject]@{ Name = "OZO Lab NAT"; SwitchType = "Internal" }), @(), "172.16.1.0/24", "OZO Lab NAT", "OZO AD Lab NAT")
            $Plan.SwitchName | Should -Be "OZO*"
            $Plan.SwitchExists | Should -BeFalse
        }
    }
    Describe "BuildRerunCommand" {
        It "puts the mode first, sorts the rest and quotes values" {
            $Bound = [Ordered]@{ Installation = [Switch]$true; Subnet = "10.0.0.0"; PrefixLength = 16; CustomISOPaths = @("C:\a.iso", "C:\b c.iso"); Verbose = [Switch]$true; WhatIf = [Switch]$true; Confirm = [Switch]$false }
            $script:Class::BuildRerunCommand("ozo-lab-implement-prerequisites", "Installation", $Bound) | Should -Be "ozo-lab-implement-prerequisites -Installation -CustomISOPaths 'C:\a.iso','C:\b c.iso' -PrefixLength 16 -Subnet '10.0.0.0'"
        }
        It "doubles single quotes, including typographic ones" {
            $Value = "O'Brien" + [String][Char]0x2019 + "s"
            $Bound = @{ LabPath = ("C:\" + $Value) }
            $script:Class::BuildRerunCommand("x", "Customization", $Bound) | Should -Be ("x -Customization -LabPath 'C:\O''Brien" + [String][Char]0x2019 + [String][Char]0x2019 + "s'")
        }
        It "quotes -Member for DOMAIN\user, names with spaces and names with quotes" {
            $script:Class::BuildRerunCommand("x", "Installation", @{ Member = "CONTOSO\alice smith" }) | Should -Be "x -Installation -Member 'CONTOSO\alice smith'"
            $script:Class::BuildRerunCommand("x", "Installation", @{ Member = "CONTOSO\o'brien" }) | Should -Be "x -Installation -Member 'CONTOSO\o''brien'"
        }
        It "doesn't repeat -<_> as text, but says to pass it again" -ForEach @("EvaluationISOs", "LinuxISOs") {
            $Bound = @{ Customization = [Switch]$true; $_ = @{ "a.iso" = "https://x" } }
            $script:Class::BuildRerunCommand("x", "Customization", $Bound) | Should -Be ("x -Customization -" + $_ + " <the same hashtable as before>")
        }
    }
    Describe "Accounts" {
        It "allows <Sid>: <Allowed>" -ForEach @(
            @{ Sid = "S-1-5-21-1-2-3-1001"; Allowed = $true }
            @{ Sid = "S-1-5-21-1-2-3-500"; Allowed = $true }
            @{ Sid = "S-1-12-1-1-2-3-4"; Allowed = $true }
            @{ Sid = "S-1-5-21-1-2-3-513"; Allowed = $false }
            @{ Sid = "S-1-5-21-1-2-3-501"; Allowed = $false }
            @{ Sid = "S-1-5-21-1-2-3-514"; Allowed = $false }
            @{ Sid = "S-1-5-21-1-2-3-5014"; Allowed = $true }
            @{ Sid = "S-1-5-21-1-2-3-515"; Allowed = $false }
            @{ Sid = "S-1-5-21-1-2-3-5130"; Allowed = $true }
            @{ Sid = "S-1-1-0"; Allowed = $false }
            @{ Sid = "S-1-5-11"; Allowed = $false }
            @{ Sid = "S-1-5-32-545"; Allowed = $false }
            @{ Sid = "S-1-5-18"; Allowed = $false }
        ) {
            ([String]::IsNullOrEmpty($script:Class::TestAllowedSid($Sid, "x"))) | Should -Be $Allowed
        }
        It "builds the removal command with the name, or with the SID for a Microsoft Entra ID account or an unknown name" {
            $script:Class::GetRemovalCommand("S-1-5-32-578", "CONTOSO\alice smith", "S-1-5-21-1-2-3-1001") | Should -Be "Remove-LocalGroupMember -SID S-1-5-32-578 -Member 'CONTOSO\alice smith'"
            $script:Class::GetRemovalCommand("S-1-5-32-578", "AzureAD\alice", "S-1-12-1-1-2-3-4") | Should -Be "Remove-LocalGroupMember -SID S-1-5-32-578 -Member 'S-1-12-1-1-2-3-4'"
            $script:Class::GetRemovalCommand("S-1-5-32-578", "S-1-5-21-1-2-3-1001", "S-1-5-21-1-2-3-1001") | Should -Be "Remove-LocalGroupMember -SID S-1-5-32-578 -Member 'S-1-5-21-1-2-3-1001'"
        }
        It "resolves .\user through the computer name, because the account lookup doesn't accept .\" {
            $Leaf = [Security.Principal.WindowsIdentity]::GetCurrent().Name.Split("\")[1]
            $Result = $script:Class::ResolveAccount((".\" + $Leaf), $Env:COMPUTERNAME)
            # Determine if the running account is a local account; a domain account has no local .\ form
            If ([Security.Principal.WindowsIdentity]::GetCurrent().Name.Split("\")[0] -eq $Env:COMPUTERNAME) {
                $Result.Sid | Should -Be ([Security.Principal.WindowsIdentity]::GetCurrent().User.Value)
            } Else {
                $Result.Error | Should -Match "Unable to find the account"
            }
        }
    }
    Describe "TestNonInteractive" {
        It "returns <Expected> for <Arguments>" -ForEach @(
            @{ Arguments = @("pwsh.dll", "-NoProfile", "-File", "x.ps1"); Expected = $false }
            @{ Arguments = @("pwsh.dll", "-NonInteractive", "-File", "x.ps1"); Expected = $true }
            @{ Arguments = @("powershell.exe", "-noni", "-c", "x"); Expected = $true }
            @{ Arguments = @("powershell.exe", "/NonInteractive"); Expected = $true }
            @{ Arguments = @("pwsh.dll", "-NoLogo"); Expected = $false }
        ) {
            $script:Class::TestNonInteractive([String[]]$Arguments) | Should -Be $Expected
        }
    }
    Describe "TestReleaseCommit" {
        It "returns an empty string only for a matching commit: <Folder> / <Expected>" -ForEach @(
            @{ Folder = "onezeroone-dev-OZO-Lab-0123abc"; Expected = "0123abcdef0123abcdef0123abcdef0123abcdef"; Ok = $true }
            @{ Folder = "onezeroone-dev-OZO-Lab-0123abcdef0123abcdef0123abcdef0123abcdef"; Expected = "0123abc"; Ok = $true }
            @{ Folder = "onezeroone-dev-OZO-Lab-0123abd"; Expected = "0123abcdef0123abcdef0123abcdef0123abcdef"; Ok = $false }
            @{ Folder = "onezeroone-dev-OZO-Lab-0123abc"; Expected = "SET-AT-RELEASE"; Ok = $false }
            @{ Folder = "onezeroone-dev-OZO-Lab-0123abc"; Expected = "0123ab"; Ok = $false }
            @{ Folder = "onezeroone-dev-Other-0123abc"; Expected = "0123abc"; Ok = $false }
            @{ Folder = "evil-onezeroone-dev-OZO-Lab-0123abc"; Expected = "0123abcdef0123abcdef0123abcdef0123abcdef"; Ok = $false }
            @{ Folder = "evil-OZO-Lab-0123abc"; Expected = "0123abcdef0123abcdef0123abcdef0123abcdef"; Ok = $false }
            @{ Folder = "onezeroone-dev-OZO-Evil-Lab-0123abc"; Expected = "0123abcdef0123abcdef0123abcdef0123abcdef"; Ok = $false }
            @{ Folder = "onezeroone-dev-OZO-Lab-0123abcX"; Expected = "0123abcdef0123abcdef0123abcdef0123abcdef"; Ok = $false }
            @{ Folder = "onezeroone-dev-OZO-Lab-0"; Expected = "0123abcdef0123abcdef0123abcdef0123abcdef"; Ok = $false }
            @{ Folder = "onezeroone-dev-OZO-Lab-123abcd"; Expected = "0123abcdef0123abcdef0123abcdef0123abcdef"; Ok = $false }
            @{ Folder = "onezeroone-dev-OZO-Lab-0123abcdef"; Expected = "0123abc999"; Ok = $false }
        ) {
            ([String]::IsNullOrEmpty($script:Class::TestReleaseCommit($Folder, $Expected))) | Should -Be $Ok
        }
    }
    Describe "GetExitCode" {
        It "returns <Expected> for <Statuses>" -ForEach @(
            @{ Statuses = @("Satisfied", "Changed"); Expected = 0 }
            @{ Statuses = @("Satisfied", "Declined", "Skipped"); Expected = 0 }
            @{ Statuses = @("Changed", "RestartRequired"); Expected = 3010 }
            @{ Statuses = @("RestartRequired", "Failed"); Expected = 1 }
            @{ Statuses = @("Failed"); Expected = 1 }
        ) {
            $script:Class::GetExitCode(@($Statuses | ForEach-Object { [PSCustomObject]@{ Status = $_ } })) | Should -Be $Expected
        }
    }
    Describe "TestLinkRefusal (PaulBlart L1)" {
        It "recognises OZOFiles' real refusal, also when wrapped, and nothing that only starts like it" {
            $Target = Join-Path -Path $TestDrive -ChildPath ("elsewhere-" + [Guid]::NewGuid().Guid)
            $null = New-Item -ItemType Directory -Path $Target
            $Link = Join-Path -Path $TestDrive -ChildPath ("linked-" + [Guid]::NewGuid().Guid)
            $null = New-Item -ItemType Junction -Path $Link -Target $Target
            Try {
                Try {
                    $null = New-OZODirectoryWithSecurity -LiteralPath (Join-Path -Path $Link -ChildPath "new") -Security (New-OZOAdminOnlyDirectorySecurity) -Confirm:$false -ErrorAction Stop
                    throw "New-OZODirectoryWithSecurity didn't refuse the junction"
                } Catch {
                    $Refusal = $_
                }
            } Finally {
                [System.IO.Directory]::Delete($Link)
            }
            $Refusal.FullyQualifiedErrorId | Should -BeExactly "OZOFilesParentIsLink,New-OZODirectoryWithSecurity"
            $script:Class::TestLinkRefusal($Refusal) | Should -BeTrue
            # Wrapped, as an error thrown through a class method can be
            $Wrapped = New-Object -TypeName System.Management.Automation.ErrorRecord -ArgumentList (New-Object -TypeName System.Management.Automation.RuntimeException -ArgumentList "wrapped", $Refusal.Exception, $Refusal), "MethodException", ([System.Management.Automation.ErrorCategory]::NotSpecified), $null
            $script:Class::TestLinkRefusal($Wrapped) | Should -BeTrue
            # IDs that only start like the module's are not link refusals
            ForEach ($Id in @("OZOFilesParentIsLinkage,New-OZODirectoryWithSecurity", "OZOFilesDirectoryLinkedX", "SomethingElse")) {
                $Other = New-Object -TypeName System.Management.Automation.ErrorRecord -ArgumentList (New-Object -TypeName System.IO.IOException -ArgumentList "other"), $Id, ([System.Management.Automation.ErrorCategory]::NotSpecified), $null
                $script:Class::TestLinkRefusal($Other) | Should -BeFalse -Because $Id
            }
        }
    }
    Describe "GetHashMessage" {
        It "shows <Length> bytes as <Expected>, whatever the culture" -ForEach @(
            @{ Length = 0; Expected = "0 KB)." }
            @{ Length = 1048575; Expected = "1024 KB)." }
            @{ Length = 1048576; Expected = "1 MB)." }
            @{ Length = 953014272; Expected = "909 MB)." }
            @{ Length = 1073741824; Expected = "1.0 GB)." }
            @{ Length = 4294967295; Expected = "4.0 GB)." }
            @{ Length = 4294967296; Expected = "4.0 GB); this can take a minute or two." }
            @{ Length = 6014152704; Expected = "5.6 GB); this can take a minute or two." }
        ) {
            # German writes a decimal comma
            $Culture = [System.Threading.Thread]::CurrentThread.CurrentCulture
            Try {
                [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo("de-DE")
                $Message = $script:Class::GetHashMessage("existing x.iso", $Length)
            } Finally {
                [System.Threading.Thread]::CurrentThread.CurrentCulture = $Culture
            }
            $Message | Should -Be ("Checking the SHA-256 hash of the existing x.iso (" + $Expected)
        }
    }
    Describe "Admin-only ACL (the OZOFiles functions the script relies on)" {
        It "builds a protected ACL owned by Administrators with full control for Administrators and SYSTEM only" {
            $Security = New-OZOAdminOnlyDirectorySecurity
            $Security.AreAccessRulesProtected | Should -BeTrue
            $Security.GetOwner([System.Security.Principal.SecurityIdentifier]).Value | Should -Be "S-1-5-32-544"
            $Rules = @($Security.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]))
            @($Rules | ForEach-Object { $_.IdentityReference.Value } | Sort-Object) | Should -Be @("S-1-5-18", "S-1-5-32-544")
            ForEach ($Rule in $Rules) { "$($Rule.FileSystemRights)" | Should -Be "FullControl" }
            Test-OZOAdminOnlyAcl -AclObject $Security | Should -BeTrue
        }
        It "gives both accounts full control of everything inside as well, so files created there aren't left with no permissions" {
            $Rules = @((New-OZOAdminOnlyDirectorySecurity).GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]))
            $Rules.Count | Should -Be 2
            ForEach ($Rule in $Rules) {
                # 3 is ContainerInherit and ObjectInherit; 0 is no propagation limit, so the entry applies to the folder and all the way down
                [Int32]$Rule.InheritanceFlags | Should -Be 3 -Because $Rule.IdentityReference.Value
                [Int32]$Rule.PropagationFlags | Should -Be 0 -Because $Rule.IdentityReference.Value
                "$($Rule.FileSystemRights)" | Should -Be "FullControl" -Because $Rule.IdentityReference.Value
            }
        }
        It "trusts <Name> as an owner: <Trusted>" -ForEach @(
            @{ Name = "Administrators"; OwnerSid = "S-1-5-32-544"; Trusted = $true }
            @{ Name = "SYSTEM"; OwnerSid = "S-1-5-18"; Trusted = $true }
            @{ Name = "Users"; OwnerSid = "S-1-5-32-545"; Trusted = $false }
            @{ Name = "Authenticated Users"; OwnerSid = "S-1-5-11"; Trusted = $false }
            @{ Name = "Everyone"; OwnerSid = "S-1-1-0"; Trusted = $false }
            @{ Name = "the account running the tests"; OwnerSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value; Trusted = $false }
        ) {
            $Acl = New-Object -TypeName System.Security.AccessControl.DirectorySecurity
            $Acl.SetOwner((New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList $OwnerSid))
            $script:Class::TestTrustedOwner($Acl) | Should -Be $Trusted
        }
        It "rejects an ACL that inherits or names another user" {
            $Inherits = New-Object -TypeName System.Security.AccessControl.DirectorySecurity
            Test-OZOAdminOnlyAcl -AclObject $Inherits | Should -BeFalse
            $Extra = New-OZOAdminOnlyDirectorySecurity
            $Extra.AddAccessRule((New-Object -TypeName System.Security.AccessControl.FileSystemAccessRule -ArgumentList (New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList "S-1-5-11"), "ReadAndExecute", "Allow"))
            Test-OZOAdminOnlyAcl -AclObject $Extra | Should -BeFalse
        }
    }
    Describe "Operator layout rights (D20)" {
        BeforeAll {
            $script:Sid = "S-1-5-21-1111111111-2222222222-3333333333-1001"
            # New-Rule function; builds an Allow entry
            Function New-Rule {
                [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper; it builds an object in memory only.')]
                Param ([String]$Sid, $Rights, [String]$Inheritance = "None", [String]$Propagation = "None")
                # Convert numbers with Enum.ToObject, which accepts the generic bits that a cast refuses
                If ($Rights -is [String]) { $Value = [System.Security.AccessControl.FileSystemRights]$Rights } Else { $Value = [Enum]::ToObject([System.Security.AccessControl.FileSystemRights], $Rights) }
                New-Object -TypeName System.Security.AccessControl.FileSystemAccessRule -ArgumentList (New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList $Sid), $Value, $Inheritance, $Propagation, "Allow"
            }
        }
        It "maps generic rights, which icacls writes on inherit-only entries, to file rights" {
            # Build the entries from SDDL, as Windows stores them, because the FileSystemAccessRule constructor refuses generic bits: GENERIC_READ and GENERIC_EXECUTE (icacls (OI)(CI)(IO)(RX)), GENERIC_ALL and GENERIC_WRITE
            $Acl = New-Object -TypeName System.Security.AccessControl.DirectorySecurity
            $Acl.SetSecurityDescriptorSddlForm(("D:P(A;OICIIO;GRGX;;;" + $script:Sid + ")(A;OICIIO;GA;;;S-1-5-32-545)(A;OICIIO;GW;;;S-1-5-11)"), [System.Security.AccessControl.AccessControlSections]::Access)
            $Rules = @($Acl.GetAccessRules($true, $false, [System.Security.Principal.SecurityIdentifier]))
            $Rules.Count | Should -Be 3
            $Mask = $script:Class::GetRightsMask(($Rules | Where-Object { $_.IdentityReference.Value -eq $script:Sid }))
            $script:Class::TestRightsWithin($Mask, $script:Class::ReadRights) | Should -BeTrue
            ($Mask -band [Int64][System.Security.AccessControl.FileSystemRights]::ReadAndExecute) | Should -Be ([Int64][System.Security.AccessControl.FileSystemRights]::ReadAndExecute)
            # GENERIC_ALL is more than Modify
            $All = $script:Class::GetRightsMask(($Rules | Where-Object { $_.IdentityReference.Value -eq "S-1-5-32-545" }))
            $script:Class::TestRightsWithin($All, $script:Class::ModifyRights) | Should -BeFalse
            # GENERIC_WRITE holds the file write rights, so it is more than read and list
            $Write = $script:Class::GetRightsMask(($Rules | Where-Object { $_.IdentityReference.Value -eq "S-1-5-11" }))
            ($Write -band [Int64][System.Security.AccessControl.FileSystemRights]::Write) | Should -Be ([Int64][System.Security.AccessControl.FileSystemRights]::Write)
            $script:Class::TestRightsWithin($Write, $script:Class::ReadRights) | Should -BeFalse
        }
        It "treats Modify as within Modify, and FullControl or Delete as beyond read and list" {
            $script:Class::TestRightsWithin($script:Class::GetRightsMask((New-Rule -Sid $script:Sid -Rights "Modify")), $script:Class::ModifyRights) | Should -BeTrue
            $script:Class::TestRightsWithin($script:Class::GetRightsMask((New-Rule -Sid $script:Sid -Rights "FullControl")), $script:Class::ModifyRights) | Should -BeFalse
            $script:Class::TestRightsWithin($script:Class::GetRightsMask((New-Rule -Sid $script:Sid -Rights "Delete")), $script:Class::ReadRights) | Should -BeFalse
        }
        It "finds a grant whatever form .NET gives the entries, and no grant that only reaches the folder itself" {
            $Acl = New-Object -TypeName System.Security.AccessControl.DirectorySecurity
            $Acl.AddAccessRule((New-Rule -Sid $script:Sid -Rights $script:Class::CreateRights))
            $Acl.AddAccessRule((New-Rule -Sid $script:Sid -Rights $script:Class::ModifyRights -Inheritance "ContainerInherit,ObjectInherit" -Propagation "InheritOnly"))
            $script:Class::TestGrant($Acl, $script:Sid, $script:Class::CreateRights, $true, $false) | Should -BeTrue
            $script:Class::TestGrant($Acl, $script:Sid, $script:Class::ModifyRights, $false, $true) | Should -BeTrue
            # Modify doesn't reach the folder itself, so the operator can't delete it
            $script:Class::TestGrant($Acl, $script:Sid, $script:Class::ModifyRights, $true, $false) | Should -BeFalse
            $script:Class::TestGrant($Acl, "S-1-3-4", $script:Class::ModifyRights, $false, $true) | Should -BeFalse
        }
        It "regression: CreateRights is exactly WriteData, AppendData, WriteExtendedAttributes and WriteAttributes, and never DELETE, DeleteSubdirectoriesAndFiles, WRITE_DAC or WRITE_OWNER" {
            [Int64]$script:Class::CreateRights | Should -Be 0x116
            ForEach ($Bit in @(0x40, 0x10000, 0x40000, 0x80000)) { ([Int64]$script:Class::CreateRights -band $Bit) | Should -Be 0 }
            $script:Class::TestRightsWithin([Int64]$script:Class::CreateRights, $script:Class::ModifyRights) | Should -BeTrue
        }
        It "builds the icacls removal command with a * before the SID" {
            $script:Class::GetIcaclsRemoval("C:\ozo-lab", $script:Sid) | Should -Be ('icacls "C:\ozo-lab" /remove:g *' + $script:Sid + ' /T /C')
        }
    }
    Describe "Creating admin-only folders (the OZOFiles function the script relies on)" {
        BeforeAll {
            # Get-DirectoryAcl function; reads a real ACL, because Get-Acl is mocked in this file
            Function Get-DirectoryAcl {
                Param ([String]$Path)
                $Info = New-Object -TypeName System.IO.DirectoryInfo -ArgumentList $Path
                # Determine if DirectoryInfo has GetAccessControl (.NET Framework); .NET 6 and later moved it to FileSystemAclExtensions
                If ($null -ne $Info.GetType().GetMethod("GetAccessControl", [Type[]]@())) {
                    return $Info.GetAccessControl()
                }
                return [System.IO.FileSystemAclExtensions]::GetAccessControl($Info)
            }
            # New-UserOnlySecurity function; a protected ACL that the unelevated account running the tests can own
            Function New-UserOnlySecurity {
                [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper; it builds an object in memory only.')]
                Param ()
                $User = [Security.Principal.WindowsIdentity]::GetCurrent().User
                $Security = New-Object -TypeName System.Security.AccessControl.DirectorySecurity
                $Security.SetOwner($User)
                $Security.SetAccessRuleProtection($true, $false)
                $Security.AddAccessRule((New-Object -TypeName System.Security.AccessControl.FileSystemAccessRule -ArgumentList $User, "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow"))
                return $Security
            }
        }
        It "creates the folder with the given ACL already in place (PaulBlart step 4 D)" {
            $Path = Join-Path -Path $TestDrive -ChildPath ("secure-" + [Guid]::NewGuid().Guid)
            $null = New-OZODirectoryWithSecurity -LiteralPath $Path -Security (New-UserOnlySecurity) -Confirm:$false
            $Acl = Get-DirectoryAcl -Path $Path
            $Acl.AreAccessRulesProtected | Should -BeTrue
            $Acl.GetOwner([System.Security.Principal.SecurityIdentifier]).Value | Should -Be ([Security.Principal.WindowsIdentity]::GetCurrent().User.Value)
            @($Acl.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]) | ForEach-Object { $_.IdentityReference.Value } | Sort-Object -Unique) | Should -Be @([Security.Principal.WindowsIdentity]::GetCurrent().User.Value)
        }
        It "refuses a path that already exists as a <Kind>, and leaves it alone" -ForEach @(
            @{ Kind = "folder"; ItemType = "Directory" }
            @{ Kind = "file"; ItemType = "File" }
        ) {
            $Path = Join-Path -Path $TestDrive -ChildPath ("existing-" + [Guid]::NewGuid().Guid)
            $null = New-Item -ItemType $ItemType -Path $Path
            { New-OZODirectoryWithSecurity -LiteralPath $Path -Security (New-UserOnlySecurity) -Confirm:$false -ErrorAction Stop } | Should -Throw "*already exists*"
            Test-Path -LiteralPath $Path | Should -BeTrue
        }
        It "creates missing parent folders only with -CreateParents, as the script asks for the staging folder" {
            $Path = Join-Path -Path $TestDrive -ChildPath ("parent-" + [Guid]::NewGuid().Guid + "\child")
            { New-OZODirectoryWithSecurity -LiteralPath $Path -Security (New-UserOnlySecurity) -Confirm:$false -ErrorAction Stop } | Should -Throw
            Test-Path -LiteralPath $Path | Should -BeFalse
            $null = New-OZODirectoryWithSecurity -LiteralPath $Path -Security (New-UserOnlySecurity) -CreateParents -Confirm:$false -ErrorAction Stop
            Test-Path -LiteralPath $Path -PathType Container | Should -BeTrue
        }
    }
}
