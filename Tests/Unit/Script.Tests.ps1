BeforeAll {
    # Get the script path; parse it and read its text
    $script:ScriptPath = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath "..\..\ozo-lab-implement-prerequisites.ps1")).ProviderPath
    $script:Tokens = $null
    $script:ParseErrors = $null
    $script:Ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$script:Tokens, [ref]$script:ParseErrors)
    $script:Text = Get-Content -LiteralPath $script:ScriptPath -Raw
    # Load the test doubles and write the script copy that runs unelevated
    . (Join-Path -Path $PSScriptRoot -ChildPath "..\Support\OZOTestDoubles.ps1")
    $script:ScriptUnderTest = New-OZOScriptUnderTest
    # Get-OZOTestCall function; returns the command calls with one of the names
    Function Get-OZOTestCall {
        Param ([String[]]$Name)
        $Found = @()
        ForEach ($Node in $script:Ast.FindAll({ Param ($Node) $Node -is [System.Management.Automation.Language.CommandAst] }, $true)) {
            If ($Name -contains $Node.GetCommandName()) { $Found += $Node }
        }
        $Found
    }
    # Get-OZOTestArgument function; returns the text of a named argument of a call, or $null
    Function Get-OZOTestArgument {
        Param ($Call, [String]$Parameter)
        $Element = $Call.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -eq $Parameter }
        # Determine if the parameter is missing
        If ($null -eq $Element) { return $null }
        # Determine if the argument is attached with a colon
        If ($null -ne $Element.Argument) { return $Element.Argument.Extent.Text }
        $Index = [Array]::IndexOf($Call.CommandElements, $Element)
        return $Call.CommandElements[$Index + 1].Extent.Text
    }
}

AfterAll {
    # Remove the global fake host
    Remove-OZOTestState
}

Describe "Script file" {
    It "parses without errors" {
        $script:ParseErrors | Should -BeNullOrEmpty
    }
    It "is ASCII" {
        @([System.IO.File]::ReadAllBytes($script:ScriptPath) | Where-Object { $_ -gt 127 }).Count | Should -Be 0
    }
    It "has no trailing whitespace" {
        @(Get-Content -LiteralPath $script:ScriptPath | Where-Object { $_ -match '[ \t]+$' }).Count | Should -Be 0
    }
    It "spells every return keyword in lowercase" {
        @($script:Tokens | Where-Object { $_.Kind -eq [System.Management.Automation.Language.TokenKind]::Return -and $_.Text -cne "return" }).Count | Should -Be 0
    }
    It "requires elevation, Windows PowerShell 5.1 or later, OZO 1.10.0, OZOFiles 1.3.0 and OZOLogger 1.2.1" {
        $Requirements = $script:Ast.ScriptRequirements
        $Requirements.IsElevationRequired | Should -BeTrue
        $Requirements.RequiredPSVersion | Should -Be ([Version]"5.1")
        $Modules = @{}
        ForEach ($Module in $Requirements.RequiredModules) { $Modules[$Module.Name] = $Module.Version }
        $Modules["OZO"] | Should -Be ([Version]"1.10.0")
        $Modules["OZOFiles"] | Should -Be ([Version]"1.3.0")
        $Modules["OZOLogger"] | Should -Be ([Version]"1.2.1")
    }
    It "sets strict mode" {
        $script:Text | Should -Match '(?m)^Set-StrictMode -Version Latest'
    }
    It "passes -ErrorAction Stop to every call that a Try block must catch" {
        $Names = @("Get-WindowsOptionalFeature", "Enable-WindowsOptionalFeature", "Get-WindowsFeature", "Install-WindowsFeature", "Get-LocalGroup", "Add-LocalGroupMember", "Get-Service", "Get-CimInstance", "Invoke-CimMethod", "Get-VMSwitch", "New-VMSwitch", "Get-NetAdapter", "Get-NetIPAddress", "New-NetIPAddress", "Get-NetNat", "New-NetNat", "Invoke-RestMethod", "Save-OZODownload", "Expand-Archive", "Copy-Item", "Move-Item", "Start-Process", "Get-Item", "Get-Acl", "Set-Acl", "New-Item", "Get-FileHash", "Restart-Computer", "Test-OZOMicrosoftSignature", "Get-OZOUserDownloadsPath", "New-OZODirectoryWithSecurity", "Get-OZOPendingReboot")
        # The local-group check is the one deliberate exception: "not found" there means "not a local group"
        $Calls = @(Get-OZOTestCall -Name $Names | Where-Object { $_.Extent.Text -notlike "Get-LocalGroup -SID `$Sid -ErrorAction SilentlyContinue" })
        $Calls.Count | Should -BeGreaterThan 30
        # Each module function that the script calls inside a Try block is among them
        ForEach ($Name in @("Test-OZOMicrosoftSignature", "Get-OZOUserDownloadsPath", "New-OZODirectoryWithSecurity", "Get-OZOPendingReboot", "Save-OZODownload")) {
            @($Calls | Where-Object { $_.GetCommandName() -eq $Name }).Count | Should -BeGreaterThan 0 -Because $Name
        }
        ForEach ($Call in $Calls) {
            Get-OZOTestArgument -Call $Call -Parameter "ErrorAction" | Should -Be "Stop" -Because $Call.Extent.Text
        }
    }
    It "passes -Confirm:`$false to every state-changing call, which runs only after the script's own ShouldProcess" {
        # Start-Process is left out, because it has no -Confirm in Windows PowerShell 5.1
        $Calls = @(Get-OZOTestCall -Name @("Add-LocalGroupMember", "New-VMSwitch", "New-NetIPAddress", "New-NetNat", "Expand-Archive", "Copy-Item", "Move-Item", "Set-Acl", "New-Item", "Remove-Item", "Restart-Computer", "New-OZODirectoryWithSecurity"))
        # An empty match would make the loop below pass without checking anything
        $Calls.Count | Should -BeGreaterThan 0
        ForEach ($Call in $Calls) {
            Get-OZOTestArgument -Call $Call -Parameter "Confirm" | Should -Be '$false' -Because $Call.Extent.Text
        }
    }
    It "calls Get-VMSwitch and Get-NetNat without -Name, which would treat the name as a wildcard pattern" {
        $Calls = @(Get-OZOTestCall -Name @("Get-VMSwitch", "Get-NetNat"))
        $Calls.Count | Should -BeGreaterThan 0
        ForEach ($Call in $Calls) {
            Get-OZOTestArgument -Call $Call -Parameter "Name" | Should -BeNullOrEmpty
        }
    }
    It "uses -LiteralPath, never -Path, for Remove-Item, Copy-Item and Move-Item (PaulBlart L1)" {
        $Calls = @(Get-OZOTestCall -Name @("Remove-Item", "Copy-Item", "Move-Item"))
        $Calls.Count | Should -BeGreaterThan 0
        ForEach ($Call in $Calls) {
            Get-OZOTestArgument -Call $Call -Parameter "Path" | Should -BeNullOrEmpty -Because $Call.Extent.Text
            Get-OZOTestArgument -Call $Call -Parameter "LiteralPath" | Should -Not -BeNullOrEmpty -Because $Call.Extent.Text
        }
    }
    It "never filters %TEMP% with -Like, as the old script did before deleting" {
        $script:Text | Should -Not -Match 'OZOADLabDirLike'
        $script:Text | Should -Not -Match 'Get-ChildItem -Path \$Env:TEMP'
    }
    It "never passes -Confirm to Start-Process, which Windows PowerShell 5.1 rejects" {
        $Calls = @(Get-OZOTestCall -Name @("Start-Process"))
        $Calls.Count | Should -BeGreaterThan 0
        ForEach ($Call in $Calls) {
            Get-OZOTestArgument -Call $Call -Parameter "Confirm" | Should -BeNullOrEmpty
        }
    }
    It "reads the real command line to detect -NonInteractive, which Get-OZOUserInteractive misses" {
        $script:Text | Should -Match ([Regex]::Escape('[Boolean] $NonInteractive = [OZOLabPrerequisites]::TestNonInteractive([System.Environment]::GetCommandLineArgs())'))
    }
    It "regression: downloads with Save-OZODownload, never Invoke-WebRequest, whose own progress bar slows Windows PowerShell 5.1" {
        @(Get-OZOTestCall -Name "Invoke-WebRequest").Count | Should -Be 0
        @(Get-OZOTestCall -Name "Save-OZODownload").Count | Should -BeGreaterThan 0
    }
    It "uses the shared OZO and OZOFiles functions, and no longer defines its own copies (1.0.1)" {
        # The local copies that the modules replace, as functions or class methods
        ForEach ($Name in @("Copy-OZOLabStream", "New-OZOLabHttpClient", "Save-OZOLabDownload")) {
            @($script:Ast.FindAll({ Param ($Node) $Node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $Node.Name -eq $Name }, $true)).Count | Should -Be 0 -Because $Name
        }
        ForEach ($Name in @("GetDesktopSids", "TestSidFormat", "GetAccountName", "GetProfilePath", "NewAdminOnlySecurity", "NewDirectoryWithSecurity", "TestAdminOnlyAcl", "TestPendingRestartKey")) {
            @($script:Ast.FindAll({ Param ($Node) $Node -is [System.Management.Automation.Language.FunctionMemberAst] -and $Node.Name -eq $Name }, $true)).Count | Should -Be 0 -Because $Name
        }
        ForEach ($Name in @("Get-OZODesktopUserSid", "Resolve-OZOAccountName", "Get-OZOUserDownloadsPath", "Test-OZOMicrosoftSignature", "Save-OZODownload", "Get-OZOPendingReboot", "New-OZOAdminOnlyDirectorySecurity", "New-OZODirectoryWithSecurity", "Test-OZOAdminOnlyAcl")) {
            @(Get-OZOTestCall -Name $Name).Count | Should -BeGreaterThan 0 -Because $Name
        }
        # Get-AuthenticodeSignature is only called through Test-OZOMicrosoftSignature now
        @(Get-OZOTestCall -Name "Get-AuthenticodeSignature").Count | Should -Be 0
    }
    It "sends a User-Agent that names this script and its version (PSScriptInfo)" {
        $Version = [Regex]::Match($script:Text, '(?m)^\s*\.VERSION (\S+)').Groups[1].Value
        $Version | Should -Not -BeNullOrEmpty
        $script:Text | Should -Match ([Regex]::Escape('Hidden [String] $UserAgent = "ozo-lab-implement-prerequisites/' + $Version + '"'))
        ForEach ($Call in @(Get-OZOTestCall -Name "Save-OZODownload")) {
            Get-OZOTestArgument -Call $Call -Parameter "UserAgent" | Should -Be '$this.UserAgent'
        }
    }
    It "never uses Invoke-Expression or reads RestartRequired" {
        $script:Text | Should -Not -Match 'Invoke-Expression|\biex\b'
        $script:Text | Should -Not -Match '\.RestartRequired\b'
    }
}

Describe "PSScriptInfo" {
    It "has version 1.0.1 and its own GUID, not the old scripts' GUIDs" {
        $script:Text | Should -Match '\.VERSION 1\.0\.1'
        $script:Text | Should -Match '\.GUID 30ec7a25-92c3-49a3-8a31-304044fb6d2b'
        $script:Text | Should -Not -Match '2a8769c1-6be2-44f3-ae17-47b4138ea2fa|63ebd3a1-0d72-4090-9226-10db30d2e82f'
    }
    It "points <_> at the OZO-Lab-Implement-Prerequisites repository" -ForEach @("LICENSEURI", "PROJECTURI", "RELEASENOTES") {
        $script:Text | Should -Match ("(?m)\." + $_ + " https://github\.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites(/\S*)?\r?$")
    }
    It "has the author, company and GPL-2.0-only copyright lines" {
        $script:Text | Should -Match '\.AUTHOR Andy Lievertz <alievertz@onezeroone\.dev>'
        $script:Text | Should -Match '\.COMPANYNAME One Zero One'
        $script:Text | Should -Match ('(?m)^    \.COPYRIGHT ' + [Regex]::Escape('Copyright (C) 2025-2026 Andy Lievertz. Released under the GNU General Public License, version 2 only (GPL-2.0-only).') + '\r?$')
    }
    It "leaves .EXTERNALMODULEDEPENDENCIES empty, because the modules are in the PowerShell Gallery and #Requires carries them" {
        # Publish-Script leaves the modules named in .EXTERNALMODULEDEPENDENCIES out of the published dependencies, so Install-Script wouldn't install them
        $Field = @($script:Text -split '\r?\n' | Where-Object { $_ -match '^\s*\.EXTERNALMODULEDEPENDENCIES\b' })
        $Field.Count | Should -Be 1
        $Field[0].Trim() | Should -BeExactly ".EXTERNALMODULEDEPENDENCIES"
        # Every module the script needs must then be in #Requires, which is where Publish-Script reads the dependencies from
        @($script:Ast.ScriptRequirements.RequiredModules.Name | Sort-Object) | Should -Be @("OZO", "OZOFiles", "OZOLogger")
    }
}

Describe "Parameters and help" {
    BeforeAll {
        $script:Help = Get-Help -Name $script:ScriptUnderTest -Full
        $script:Command = Get-Command -Name $script:ScriptUnderTest
        $script:ParamBlock = $script:Ast.ParamBlock
    }
    It "supports ShouldProcess with ConfirmImpact Medium and has no default parameter set" {
        $Binding = $script:ParamBlock.Attributes | Where-Object { $_.TypeName.Name -eq "CmdletBinding" }
        ($Binding.NamedArguments | Where-Object { $_.ArgumentName -eq "SupportsShouldProcess" }).Argument.Extent.Text | Should -Be '$true'
        ($Binding.NamedArguments | Where-Object { $_.ArgumentName -eq "ConfirmImpact" }).Argument.Value | Should -Be "Medium"
        @($Binding.NamedArguments | Where-Object { $_.ArgumentName -eq "DefaultParameterSetName" }).Count | Should -Be 0
    }
    It "has exactly the Customization and Installation parameter sets, each with its mandatory switch" {
        @($script:Command.ParameterSets.Name | Sort-Object) | Should -Be @("Customization", "Installation")
        ForEach ($Set in @("Customization", "Installation")) {
            $Parameter = ($script:Command.ParameterSets | Where-Object { $_.Name -eq $Set }).Parameters | Where-Object { $_.Name -eq $Set }
            $Parameter.IsMandatory | Should -BeTrue
            $Parameter.ParameterType | Should -Be ([System.Management.Automation.SwitchParameter])
        }
    }
    It "puts <Name> in <Sets>" -ForEach @(
        @{ Name = "FeatureName"; Sets = "Customization,Installation" }
        @{ Name = "InternalIP"; Sets = "Customization,Installation" }
        @{ Name = "InternalSwitchName"; Sets = "Customization,Installation" }
        @{ Name = "LocalGroup"; Sets = "Customization,Installation" }
        @{ Name = "Member"; Sets = "Customization,Installation" }
        @{ Name = "PrefixLength"; Sets = "Customization,Installation" }
        @{ Name = "Subnet"; Sets = "Customization,Installation" }
        @{ Name = "OscdimgExePath"; Sets = "Customization" }
        @{ Name = "SimExePath"; Sets = "Customization" }
        @{ Name = "WinAdkFileUri"; Sets = "Customization" }
        @{ Name = "WinAdkPath"; Sets = "Customization" }
        @{ Name = "LabPath"; Sets = "Customization" }
        @{ Name = "LabZipPath"; Sets = "Customization" }
        @{ Name = "LabReleaseUri"; Sets = "Customization" }
        @{ Name = "EvaluationISOs"; Sets = "Customization" }
        @{ Name = "LinuxISOs"; Sets = "Customization" }
        @{ Name = "LabReleaseCommit"; Sets = "Customization" }
        @{ Name = "CustomISOPaths"; Sets = "Installation" }
    ) {
        $Actual = @($script:Command.ParameterSets | Where-Object { $_.Parameters.Name -contains $Name } | ForEach-Object { $_.Name } | Sort-Object) -join ","
        $Actual | Should -Be $Sets
    }
    It "keeps the old parameter name <Alias> as an alias of <Name>" -ForEach @(
        @{ Name = "InternalSwitchName"; Alias = "HyperVSwitch" }
        @{ Name = "LabPath"; Alias = "OZOADLabPath" }
        @{ Name = "LabZipPath"; Alias = "OZOADLabZipPath" }
        @{ Name = "LabReleaseUri"; Alias = "OZOADLabZipUri" }
        @{ Name = "Member"; Alias = "Account" }
    ) {
        $script:Command.Parameters[$Name].Aliases | Should -Contain $Alias
    }
    It "has no alias for the dropped or retyped old parameters OZOADLabDirLike and OZOADLabISOs" {
        $All = @($script:Command.Parameters.Values | ForEach-Object { $_.Name; $_.Aliases })
        $All | Should -Not -Contain "OZOADLabDirLike"
        $All | Should -Not -Contain "OZOADLabISOs"
    }
    It "defaults <Name> to <Default>" -ForEach @(
        @{ Name = "FeatureName"; Default = '"Microsoft-Hyper-V-All"' }
        @{ Name = "InternalIP"; Default = '"172.16.1.1"' }
        @{ Name = "InternalSwitchName"; Default = '"OZO Lab NAT"' }
        @{ Name = "LocalGroup"; Default = '"S-1-5-32-578"' }
        @{ Name = "PrefixLength"; Default = '24' }
        @{ Name = "Subnet"; Default = '"172.16.1.0"' }
        @{ Name = "WinAdkFileUri"; Default = '"https://go.microsoft.com/fwlink/?linkid=2289980"' }
        @{ Name = "WinAdkPath"; Default = '""' }
        @{ Name = "LabPath"; Default = '(Join-Path -Path $Env:SystemDrive -ChildPath "ozo-lab")' }
        @{ Name = "LabZipPath"; Default = '""' }
        @{ Name = "LabReleaseUri"; Default = '"https://api.github.com/repos/onezeroone-dev/OZO-Lab/releases/tags/v2.0.0"' }
        @{ Name = "LabReleaseCommit"; Default = '"fa926cf2b1cc5788b359ee3642ac100ddc12e09f"' }
    ) {
        $Parameter = $script:ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq $Name }
        $Parameter.DefaultValue.Extent.Text | Should -Be $Default
    }
    It "never defaults to the ADK link that now serves the Windows Driver Kit, or to the latest OZO Lab release (PaulBlart M1, L3)" {
        $script:Text | Should -Not -Match 'linkid=2128854'
        $script:Text | Should -Not -Match 'releases/latest'
    }
    It "pins a SHA-256 hash for each default evaluation ISO (PaulBlart L4)" {
        $Default = ($script:ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq "EvaluationISOs" }).DefaultValue.Extent.Text
        ([Regex]::Matches($Default, 'Sha256 = "[0-9A-F]{64}"')).Count | Should -Be 2
    }
    It "pins <Name> to the version ozo-lab-customize-isos customizes, from <First> and then the archive" -ForEach @(
        @{ Name = "almalinux.iso"; Hash = "d842df0dca98a3bf79c84cfcce49505ba7a7f56f03dcb02639b8377410154f4d"; First = "https://repo.almalinux.org/almalinux/10.3/isos/x86_64/AlmaLinux-10.3-x86_64-boot.iso"; Second = "https://vault.almalinux.org/10.3/isos/x86_64/AlmaLinux-10.3-x86_64-boot.iso" }
        @{ Name = "debian.iso"; Hash = "3770c7a54890f7574a68a8b402e553806a81d6bccfb379554caad3a9a857931e"; First = "https://cdimage.debian.org/cdimage/release/13.8.0/amd64/iso-cd/debian-13.8.0-amd64-netinst.iso"; Second = "https://cdimage.debian.org/cdimage/archive/13.8.0/amd64/iso-cd/debian-13.8.0-amd64-netinst.iso" }
    ) {
        $Default = ($script:ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq "LinuxISOs" }).DefaultValue.SafeGetValue()
        $Default.Count | Should -Be 2
        $Default[$Name].Sha256 | Should -Be $Hash
        @($Default[$Name].Uri) | Should -Be @($First, $Second)
    }
    It "has a synopsis, a description, examples for both modes, inputs, outputs, links and notes" {
        $script:Help.Synopsis | Should -Not -BeNullOrEmpty
        ($script:Help.Description | Out-String) | Should -Match "3010"
        # Match the key words, not the sentence, so a reword that keeps the promise doesn't break the test
        # Tie Windows Server and "untested" into one sentence, so neither word can be satisfied by another sentence
        (($script:Help.Description | Out-String) -replace '\s+', ' ') | Should -Match "\bWindows Server\b[^.]*\buntested\b"
        ($script:Help.Examples | Out-String) | Should -Match "-Customization"
        ($script:Help.Examples | Out-String) | Should -Match "-Installation"
        ($script:Help.Examples | Out-String) | Should -Match ([Regex]::Escape("-Installation -Member 'CONTOSO\alice'"))
        $MemberHelp = (($script:Help.parameters.parameter | Where-Object { $_.name -eq "Member" }).description | Out-String) -replace '\s+', ' '
        # Tie Entra ID accounts and "untested" into one sentence; "Entra ID" alone also matches the sentence about groups
        $MemberHelp | Should -Match "\bEntra ID accounts\b[^.]*\b(untested|haven't been tested|have not been tested|not (yet )?tested)\b"
        ($script:Help.inputTypes | Out-String) | Should -Not -BeNullOrEmpty
        ($script:Help.returnValues | Out-String) | Should -Match "OZOLabPrerequisiteResult"
        ($script:Help.relatedLinks | Out-String) | Should -Match "github.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites"
        ($script:Help.alertSet | Out-String) | Should -Match "Administrator"
    }
    It "has the copyright and GPL-2.0-only notice in .NOTES, and nothing after it" {
        $Notes = ($script:Help.alertSet | Out-String) -replace '\s+', ' '
        $Notes | Should -Match ([Regex]::Escape("Copyright (C) 2025-2026 Andy Lievertz. SPDX-License-Identifier: GPL-2.0-only."))
        $Notes.Trim() | Should -Match "for details\.$"
    }
    It "documents the <_> parameter, with a HelpMessage matching its first sentence" -ForEach @("Customization", "Installation", "FeatureName", "InternalIP", "InternalSwitchName", "LocalGroup", "Member", "PrefixLength", "Subnet", "OscdimgExePath", "SimExePath", "WinAdkFileUri", "WinAdkPath", "LabPath", "LabZipPath", "LabReleaseUri", "LabReleaseCommit", "EvaluationISOs", "LinuxISOs", "CustomISOPaths") {
        $Name = $_
        $HelpText = (($script:Help.parameters.parameter | Where-Object { $_.name -eq $Name }).description | Out-String).Trim()
        $HelpText | Should -Not -BeNullOrEmpty
        $Parameter = $script:ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq $Name }
        $HelpMessage = (($Parameter.Attributes | Where-Object { $_.TypeName.Name -eq "Parameter" }).NamedArguments | Where-Object { $_.ArgumentName -eq "HelpMessage" }).Argument.Value
        # A missing HelpMessage would make the pattern "*", which matches anything
        $HelpMessage | Should -Not -BeNullOrEmpty
        ($HelpText -replace '\s+', ' ') | Should -BeLike ([WildcardPattern]::Escape($HelpMessage) + "*")
    }
    It "marks the release commit pin as a release step, next to the parameter" {
        # Match the key words on one comment line, not the sentence
        $Lines = @($script:Text -split '\r?\n')
        $Marker = @($Lines | Where-Object { $_ -match '^\s*#.*RELEASE STEP' })
        $Marker.Count | Should -Be 1
        # The line after the marker must declare the -LabReleaseCommit parameter
        $Lines[[Array]::IndexOf($Lines, $Marker[0]) + 1] | Should -Match '\[String\]\$LabReleaseCommit\b'
        $Marker[0] | Should -Not -Match "SET-AT-RELEASE"
        $Marker[0] | Should -Match "v2\.0\.0"
        $Marker[0] | Should -Match "commit SHA"
    }
    It "names in the -Member help each refused account and RID, local groups, and the warning not to give it a group" {
        $MemberHelp = (($script:Help.parameters.parameter | Where-Object { $_.name -eq "Member" }).description | Out-String) -replace '\s+', ' '
        # Match each refused account and RID, and the warning about groups, not the sentence
        ForEach ($Pattern in @("\bGuest\b", "\b501\b", "Domain Users", "\b513\b", "Domain Guests", "\b514\b", "Domain Computers", "\b515\b", "local groups", "group from a user", "don't give it a group")) {
            $MemberHelp | Should -Match $Pattern -Because ("the -Member help must name " + $Pattern)
        }
    }
    It "explains which account is added in both modes' descriptions, so each role reads it (D5)" {
        # Check each mode's own paragraph for the key words, rather than counting an exact sentence
        $Paragraphs = @((@($script:Help.Description | ForEach-Object { $_.Text }) -join "`n") -split '\r?\n\s*\r?\n')
        ForEach ($Mode in @("-Customization", "-Installation")) {
            $Paragraph = @($Paragraphs | Where-Object { $_.TrimStart().StartsWith($Mode + " ") })
            $Paragraph.Count | Should -Be 1 -Because ("the description needs one paragraph for " + $Mode)
            # Tie the group and the account running the script into one sentence; the mode's step list names the group on its own
            ($Paragraph[0] -replace '\s+', ' ') | Should -Match "\bHyper-V Administrators group\b[^.]*\bthe (one|account) running the script\b" -Because $Mode
        }
    }
    It "names in the -LabPath help the operator's access, the one-operator rule, the icacls command and the local-administrator warning (D20)" {
        $LabHelp = (($script:Help.parameters.parameter | Where-Object { $_.name -eq "LabPath" }).description | Out-String) -replace '\s+', ' '
        ForEach ($Pattern in @("\bBuilds\\Windows Client\b[^.]*\bBuilds\\Windows Server\b[^.]*\bBuilds\\AlmaLinux\b[^.]*\bBuilds\\Debian\b[^.]*\boperator\b[^.]*\bedit\b", "\bMount\b[^.]*\badministrators only\b", "\bone operator\b", "\bicacls\b", "\blocal administrator\b[^.]*\bwarns\b")) {
            $LabHelp | Should -Match $Pattern -Because ("the -LabPath help must say " + $Pattern)
        }
        (($script:Help.alertSet | Out-String) -replace '\s+', ' ') | Should -Match "System Image Manager as Administrator"
    }
    It "documents WhatIf and Confirm" {
        ForEach ($Name in @("WhatIf", "Confirm")) {
            (($script:Help.parameters.parameter | Where-Object { $_.name -eq $Name }).description | Out-String).Trim() | Should -Not -BeNullOrEmpty
        }
    }
}

Describe "Parameter binding" {
    BeforeAll {
        Add-OZOTestFailClosedMock
    }
    BeforeEach {
        Add-OZOTestMock
    }
    AfterEach {
        Restore-OZOTestEnvironmentVariable
    }
    It "rejects <Case> before doing anything" -ForEach @(
        @{ Case = "neither mode switch"; Arguments = @{} }
        @{ Case = "both mode switches"; Arguments = @{ Customization = $true; Installation = $true } }
        @{ Case = "an Installation parameter with -Customization"; Arguments = @{ Customization = $true; CustomISOPaths = "C:\x.iso" } }
        @{ Case = "a Customization parameter with -Installation"; Arguments = @{ Installation = $true; LabPath = "C:\x" } }
    ) {
        { & $script:ScriptUnderTest @Arguments } | Should -Throw -ErrorId "AmbiguousParameterSet*"
        Should -Invoke -CommandName New-OZOLogger -Times 0 -Exactly
    }
    It "rejects an empty -<_>" -ForEach @("FeatureName", "InternalIP", "InternalSwitchName", "LocalGroup", "Subnet", "LabPath", "Member") {
        $Arguments = @{ Customization = $true }
        $Arguments[$_] = ""
        { & $script:ScriptUnderTest @Arguments } | Should -Throw -ErrorId "ParameterArgumentValidationError*"
        Should -Invoke -CommandName New-OZOLogger -Times 0 -Exactly
    }
    It "rejects a prefix length of 33" {
        { & $script:ScriptUnderTest -Installation -PrefixLength 33 } | Should -Throw -ErrorId "ParameterArgumentValidationError*"
    }
}

Describe "Test seam" {
    BeforeAll {
        Add-OZOTestFailClosedMock
    }
    BeforeEach {
        Add-OZOTestMock
    }
    AfterEach {
        Restore-OZOTestEnvironmentVariable
    }
    It "loads the class without running anything when dot-sourced" {
        $Loaded = & {
            . $script:ScriptUnderTest -Installation
            [OZOLabPrerequisites] -as [Type]
        }
        $Loaded | Should -Not -BeNullOrEmpty
        Should -Invoke -CommandName New-OZOLogger -Times 0 -Exactly
        Should -Invoke -CommandName Get-WindowsOptionalFeature -Times 0 -Exactly
    }
    It "pins -LabReleaseCommit to a full commit that the release folder check accepts" {
        # Read the default without its quotes; it must be a full, lowercase commit, because any 7 to 40 hex digits would pass the folder check
        $Default = ($script:Ast.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq "LabReleaseCommit" }).DefaultValue.SafeGetValue()
        $Default | Should -MatchExactly '^[0-9a-f]{40}$'
        # Load the class; GitHub names the zipball's top folder after the first 7 hex digits of the commit, and an empty string means the commits match
        $Class = & {
            . $script:ScriptUnderTest -Installation
            [OZOLabPrerequisites]
        }
        $Class::TestReleaseCommit(("onezeroone-dev-OZO-Lab-" + $Default.Substring(0, 7)), $Default) | Should -BeExactly ""
    }
}
