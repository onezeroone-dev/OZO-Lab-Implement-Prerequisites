<#
    .SYNOPSIS
    Extracts the exact OZO, OZOLogger and OZOFiles versions the script requires from their repositories' Git tags, and imports them, for the OZO-Lab-Implement-Prerequisites unit tests.
    .DESCRIPTION
    Dot-source this script in a BeforeAll block, before the script under test is run or dot-sourced, and call Remove-OZOTestPinnedModule in AfterAll (Remove-OZOTestState does).

    The script requires OZO 1.11.0, OZOLogger 1.2.2 and OZOFiles 1.4.0 exactly (RequiredVersion). So the tests use those versions and no others: this file reads each one from its release tag (v1.11.0, v1.2.2, v1.4.0) in the module's repository, cloned beside this one, with "git archive". It never reads a module repository's working tree, never checks anything out and never changes that repository, so the branch it is on and any uncommitted work there don't matter. It never uses a copy from the PowerShell Gallery or one installed on this computer. It throws, and so fails the run, if Git or a repository is missing, a tag is missing (fetch the tags), or a tag holds another version.

    Each module is extracted to its own folder, <root>\<Name>\<Name>, so a test can give a child process any one of them without the others; <root> is "OZO.Test.ImplementPrerequisites.<process ID>" in the temporary folder, the same for every test file in a run, because a module loaded from one path must not be loaded again from another. The modules are imported in the script's #Requires order, OZOLogger before OZOFiles, so OZOFiles' own requirement (OZOLogger 1.1.0 or later) is met by the exact OZOLogger and no installed copy is loaded. It throws if another copy of a module is already loaded.

    $script:OZOPinnedModule holds each module's exact version, tag, manifest path and module folder (the folder to put in PSModulePath), for tests that start child processes.
#>

# Set the modules the script requires, in its #Requires order, with the exact version of each and the tag that holds it; written out here, not read from the script, so a change to the script's #Requires line fails the tests until this list is changed with it
$script:OZOPinnedModule = [Ordered]@{
    OZO       = [PSCustomObject]@{ Repository = "OZO-PowerShell-Module"; Tag = "v1.11.0"; Version = [Version]"1.11.0"; ModuleFolder = ""; Manifest = "" }
    OZOLogger = [PSCustomObject]@{ Repository = "OZOLogger-PowerShell-Module"; Tag = "v1.2.2"; Version = [Version]"1.2.2"; ModuleFolder = ""; Manifest = "" }
    OZOFiles  = [PSCustomObject]@{ Repository = "OZOFiles-PowerShell-Module"; Tag = "v1.4.0"; Version = [Version]"1.4.0"; ModuleFolder = ""; Manifest = "" }
}
# Set the folder the tags are extracted to; the process ID keeps it the same for every test file in this run and apart from any other run
$script:OZOPinnedModuleRoot = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ("OZO.Test.ImplementPrerequisites." + $PID)

# Invoke-OZOTestGit function
Function Invoke-OZOTestGit {
    <#
        .SYNOPSIS
        Runs Git with the given arguments and returns its exit code and its output and errors as one string.
        .EXAMPLE
        Invoke-OZOTestGit -ArgumentList @("-C", $Repository, "rev-parse", "--verify", "refs/tags/v1.11.0")
        Checks that the tag exists.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    Param ([Parameter(Mandatory = $true)][String[]]$ArgumentList)
    # Get Git; throw if it isn't installed, because the tests can't then read the tags
    $Git = @(Get-Command -Name git.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1)
    # Determine if Git is missing
    If ($Git.Count -eq 0) {
        # Git is missing; throw
        throw "The tests need Git (git.exe on the PATH): they read the exact module versions the script requires from the module repositories' tags."
    }
    # Keep the preference at Continue in this function only; in Windows PowerShell 5.1, Git's standard error would otherwise stop the caller before the exit code is read
    $ErrorActionPreference = "Continue"
    # Run Git, with its errors merged into its output as strings
    $Lines = @(& $Git[0].Source @ArgumentList 2>&1 | ForEach-Object { [String]$_ })
    # Return
    return [PSCustomObject]@{ Code = $LASTEXITCODE; Out = ($Lines -join "`n") }
}

# Remove-OZOTestPinnedModule function
Function Remove-OZOTestPinnedModule {
    <#
        .SYNOPSIS
        Removes the folder the module tags were extracted to. The modules stay loaded; the next test file extracts them again to the same path.
        .EXAMPLE
        AfterAll { Remove-OZOTestPinnedModule }
        Cleans up after the tests in a file.
    #>

    # Parameters
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper; it removes only the folder this file created in the temporary folder.')]
    [CmdletBinding()]
    Param ()
    # Determine if the folder exists; it holds only extracted files, never a link
    If ((Test-Path -LiteralPath $script:OZOPinnedModuleRoot -PathType Container) -eq $true) {
        # Folder exists; remove it
        Remove-Item -LiteralPath $script:OZOPinnedModuleRoot -Recurse -Force -ErrorAction Stop
    }
}

# Remove what an earlier test file, or an earlier process with the same ID, left behind
Remove-OZOTestPinnedModule
# Try to create the folder, then extract and import the modules; a failure here stops the caller (OZOTestDoubles.ps1) before Remove-OZOTestState is defined, so no AfterAll would remove the folder
Try {
    # Create the folder
    $null = New-Item -ItemType Directory -Path $script:OZOPinnedModuleRoot -ErrorAction Stop
    # Load the ZipFile class, which Windows PowerShell 5.1 doesn't load by default
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    # Iterate over the modules to extract each one from its tag
    ForEach ($ModuleName in $script:OZOPinnedModule.Keys) {
        # Get the module's entry and the full path of its repository, beside this one
        $PinnedModule = $script:OZOPinnedModule[$ModuleName]
        $Repository = [System.IO.Path]::GetFullPath((Join-Path -Path $PSScriptRoot -ChildPath ("..\..\..\" + $PinnedModule.Repository)))
        # Determine if the repository is missing
        If ((Test-Path -LiteralPath $Repository -PathType Container) -eq $false) {
            # Repository is missing; throw, rather than let the tests load another copy
            throw ("The tests need the " + $PinnedModule.Repository + " repository at " + $Repository + ", with its tag " + $PinnedModule.Tag + "; clone it beside this repository.")
        }
        # Set the tag's full reference, so a branch of the same name can't stand in for it
        $TagRef = "refs/tags/" + $PinnedModule.Tag
        # Determine if the tag is missing; a missing tag fails the run, it never skips a test
        If ((Invoke-OZOTestGit -ArgumentList @("-C", $Repository, "rev-parse", "--verify", "--quiet", ($TagRef + "^{commit}"))).Code -ne 0) {
            # Tag is missing; throw
            throw ("The tag " + $PinnedModule.Tag + " isn't in " + $Repository + "; the tests take " + $ModuleName + " " + $PinnedModule.Version + " from it. Run 'git fetch --tags' there.")
        }
        # Write the module's folder at the tag to a zip archive; this reads the repository and changes nothing in it
        $Zip = Join-Path -Path $script:OZOPinnedModuleRoot -ChildPath ($ModuleName + ".zip")
        $Archive = Invoke-OZOTestGit -ArgumentList @("-C", $Repository, "archive", "--format=zip", ("--output=" + $Zip), $TagRef, "--", $ModuleName)
        # Determine if the archive failed
        If ($Archive.Code -ne 0 -or (Test-Path -LiteralPath $Zip -PathType Leaf) -eq $false) {
            # Archive failed; throw with Git's output
            throw ("git archive of " + $ModuleName + " at " + $PinnedModule.Tag + " in " + $Repository + " exited with " + $Archive.Code + ": " + $Archive.Out)
        }
        # Extract it to the module's own folder, <root>\<Name>\<Name>, and remove the archive
        $PinnedModule.ModuleFolder = Join-Path -Path $script:OZOPinnedModuleRoot -ChildPath $ModuleName
        [System.IO.Compression.ZipFile]::ExtractToDirectory($Zip, $PinnedModule.ModuleFolder)
        Remove-Item -LiteralPath $Zip -Force -ErrorAction Stop
        # Set the path of the manifest inside the extracted folder
        $PinnedModule.Manifest = Join-Path -Path $PinnedModule.ModuleFolder -ChildPath ($ModuleName + "\" + $ModuleName + ".psd1")
        # Determine if the tag holds no manifest, or another version than the one the script requires
        If ((Test-Path -LiteralPath $PinnedModule.Manifest -PathType Leaf) -eq $false -or [Version](Import-PowerShellDataFile -LiteralPath $PinnedModule.Manifest).ModuleVersion -ne $PinnedModule.Version) {
            # Wrong content; throw
            throw ("The tag " + $PinnedModule.Tag + " in " + $Repository + " doesn't hold " + $ModuleName + " " + $PinnedModule.Version + " at " + $ModuleName + "\" + $ModuleName + ".psd1.")
        }
    }
    # Iterate over the modules to import each one, once per session and in the #Requires order; importing a module with classes again can hide mocks from them on 5.1
    ForEach ($ModuleName in $script:OZOPinnedModule.Keys) {
        # Get the module's entry, the folder its manifest is in, and any copies already loaded
        $PinnedModule = $script:OZOPinnedModule[$ModuleName]
        $PinnedModuleBase = Split-Path -Path $PinnedModule.Manifest -Parent
        $LoadedModule = @(Get-Module -Name $ModuleName)
        # Determine if the module isn't loaded yet
        If ($LoadedModule.Count -eq 0) {
            # Not loaded; import the copy from the tag
            Import-Module -Name $PinnedModule.Manifest -ErrorAction Stop
        # ElseIf determine if another copy is loaded
        } ElseIf ($LoadedModule.Count -gt 1 -or [String]::Equals($LoadedModule[0].ModuleBase.TrimEnd("\"), $PinnedModuleBase.TrimEnd("\"), [System.StringComparison]::OrdinalIgnoreCase) -eq $false) {
            # Another copy is loaded; throw, because the tests must run against the copy from the tag
            throw ("Another copy of " + $ModuleName + " is loaded (" + (@($LoadedModule | ForEach-Object { $_.ModuleBase }) -join "; ") + "). Run the tests in a new session.")
        }
    }
    # Success
} Catch {
    # Failure; keep the error, so the folder can be removed before it is thrown again
    $SetupError = $_
    # Try to remove the folder, so a failed run leaves nothing behind
    Try {
        Remove-OZOTestPinnedModule
        # Success
    } Catch {
        # Failure; warn, so that this failure doesn't hide the one that stopped the setup
        Write-Warning -Message ("Couldn't remove " + $script:OZOPinnedModuleRoot + ": " + $_.Exception.Message)
    }
    # Throw the error that stopped the setup
    throw $SetupError
}
