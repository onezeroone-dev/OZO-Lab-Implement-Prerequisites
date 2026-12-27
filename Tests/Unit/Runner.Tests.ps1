# Tests of the unit-test runner itself, Tests\Invoke-UnitTests.ps1: its exit code (0 or 1, never the number of failures), the lines that state the numbers of failures and skipped tests, and -Path; each test runs a copy of the runner, with a small Unit folder of its own, as a -File child
BeforeAll {
    # Determine if the session is elevated
    If ((New-Object -TypeName Security.Principal.WindowsPrincipal -ArgumentList ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -eq $true) {
        # Session is elevated; refuse to run, as the runner does
        throw "Run the unit tests in a session that isn't elevated."
    }
    $script:RunnerPath = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath "..\Invoke-UnitTests.ps1")).ProviderPath
    # The child is the edition and bitness these tests run in, so it finds the same Pester
    $script:Exe = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName

    # Copy the runner beside a Unit folder that holds only the given test file, run it as a -File child and return its output, without colour codes, and its exit code, read in PowerShell, which keeps all 32 bits of it; -OtherFiles writes more files, named by their paths below the copy's Tests folder, and -PathBelowTests passes one such path to the runner as -Path
    Function Invoke-RunnerCopy {
        Param ([String]$Case, [String]$TestFileText, [String[]]$Arguments = @(), [Hashtable]$OtherFiles = @{}, [String]$PathBelowTests = "")
        # Create the copy's Tests folder, with its Unit folder, and copy the runner into it
        $Tests = Join-Path -Path $TestDrive -ChildPath ("OZO.Test.Runner." + $Case + "\Tests")
        $null = New-Item -ItemType Directory -Path (Join-Path -Path $Tests -ChildPath "Unit") -Force
        Copy-Item -LiteralPath $script:RunnerPath -Destination $Tests
        # Write the test file that the runner runs by default
        [System.IO.File]::WriteAllText((Join-Path -Path $Tests -ChildPath "Unit\Case.Tests.ps1"), $TestFileText, [System.Text.Encoding]::ASCII)
        # Iterate over the other files; write each one below the copy's Tests folder
        ForEach ($Name in $OtherFiles.Keys) {
            $null = New-Item -ItemType Directory -Path (Split-Path -Path (Join-Path -Path $Tests -ChildPath $Name) -Parent) -Force
            [System.IO.File]::WriteAllText((Join-Path -Path $Tests -ChildPath $Name), $OtherFiles[$Name], [System.Text.Encoding]::ASCII)
        }
        # Determine if a path was given for -Path
        If ($PathBelowTests -ne "") {
            # Path given; pass it to the runner
            $Arguments = @($Arguments) + @("-Path", (Join-Path -Path $Tests -ChildPath $PathBelowTests))
        }
        # Set an exit code the runner never gives, so a child that doesn't start can't pass for one that did
        $global:LASTEXITCODE = -999
        # Standard error is merged below, so a failure shows in the output; Windows PowerShell 5.1 turns it into ErrorRecords, so set the preference to Continue, or the first one could stop the test
        $ErrorActionPreference = "Continue"
        # Run the copy; remove the colour codes from its output
        $Lines = @(& $script:Exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path -Path $Tests -ChildPath "Invoke-UnitTests.ps1") @Arguments 2>&1 | ForEach-Object { ([String]$_) -replace '\x1b\[[0-9;]*m', '' })
        # Return
        return [PSCustomObject]@{ Out = ($Lines -join "`n"); Code = $LASTEXITCODE }
    }
}

Describe "Invoke-UnitTests.ps1 exit code and counts (1.0.5)" {
    It "regression: exits 1, not the number of failures, and states the number, when <Failures> tests fail" -ForEach @(
        @{ Failures = 3 }
        @{ Failures = 256 }
    ) {
        # The runner once exited with the number of failures; a shell that keeps only the low eight bits of an exit code read 256 as 0
        $Run = Invoke-RunnerCopy -Case ("Fail" + $Failures) -TestFileText ('Describe "OZO.Test.Runner" { It "fails <_>" -ForEach @(1..' + $Failures + ') { $_ | Should -Be 0 }; It "passes" { 1 | Should -Be 1 } }')
        # The child really ran the tests and counted the failures; it didn't stop for another reason, which would also exit 1
        $Run.Out | Should -Match ("Tests Passed: 1, Failed: " + $Failures + ", Skipped: 0,")
        $Run.Out | Should -Match ("(?m)^Failed: " + $Failures + " test\(s\), 0 test file\(s\), 0 setup block\(s\)\s*$")
        $Run.Code | Should -Be 1
    }
    It "states the number of failures with -Output None, when Pester writes nothing, and exits 1" {
        $Run = Invoke-RunnerCopy -Case "Quiet" -Arguments @("-Output", "None") -TestFileText 'Describe "OZO.Test.Runner" { It "fails <_>" -ForEach @(1..2) { $_ | Should -Be 0 } }'
        $Run.Out | Should -Not -Match "Tests Passed:"
        $Run.Out | Should -Match "(?m)^Failed: 2 test\(s\), 0 test file\(s\), 0 setup block\(s\)\s*$"
        $Run.Code | Should -Be 1
    }
    It "exits 1 when a test file can't be loaded, though no test failed" {
        $Run = Invoke-RunnerCopy -Case "Broken" -TestFileText 'throw "OZO.Test.Runner: this file fails to load"'
        $Run.Out | Should -Match "OZO\.Test\.Runner: this file fails to load"
        $Run.Out | Should -Match "Tests Passed: 0, Failed: 0, Skipped: 0,"
        $Run.Out | Should -Match "(?m)^Failed: 0 test\(s\), 1 test file\(s\), 0 setup block\(s\)\s*$"
        $Run.Code | Should -Be 1
    }
    It "exits 1 when a BeforeAll block fails" {
        $Run = Invoke-RunnerCopy -Case "Setup" -TestFileText 'Describe "OZO.Test.Runner" { BeforeAll { throw "OZO.Test.Runner: this setup fails" }; It "never runs" { 1 | Should -Be 1 } }'
        $Run.Out | Should -Match "OZO\.Test\.Runner: this setup fails"
        $Run.Out | Should -Match "(?m)^Failed: \d+ test\(s\), 0 test file\(s\), 1 setup block\(s\)\s*$"
        $Run.Code | Should -Be 1
    }
    It "exits 0 when every test passes, and still 0 when one is skipped, with a warning that names it and the number of skipped tests" {
        $Run = Invoke-RunnerCopy -Case "Pass" -TestFileText 'Describe "OZO.Test.Runner" { It "passes" { 1 | Should -Be 1 }; It "is skipped" { Set-ItResult -Skipped -Because "OZO.Test.Runner says so" } }'
        $Run.Out | Should -Match "Skipped: OZO\.Test\.Runner\.is skipped \(OZO\.Test\.Runner says so\)"
        $Run.Out | Should -Match "Tests Passed: 1, Failed: 0, Skipped: 1,"
        $Run.Out | Should -Match "(?m)^Skipped tests: 1\s*$"
        $Run.Out | Should -Not -Match "(?m)^Failed: \d+ test\(s\)"
        $Run.Code | Should -Be 0
    }
    It "states 'Skipped tests: 0' and exits 0 when every test passes and none is skipped" {
        $Run = Invoke-RunnerCopy -Case "PassAll" -TestFileText 'Describe "OZO.Test.Runner" { It "passes" { 1 | Should -Be 1 } }'
        $Run.Out | Should -Match "Tests Passed: 1, Failed: 0, Skipped: 0,"
        $Run.Out | Should -Match "(?m)^Skipped tests: 0\s*$"
        $Run.Code | Should -Be 0
    }
    It "warns '(no reason given)' for a test skipped with -Skip and for one skipped by Set-ItResult -Skipped without -Because, and exits 0" {
        $Run = Invoke-RunnerCopy -Case "SkipBare" -TestFileText 'Describe "OZO.Test.Runner" { It "passes" { 1 | Should -Be 1 }; It "is skipped" -Skip { 1 | Should -Be 0 }; It "is skipped in its body" { Set-ItResult -Skipped } }'
        $Run.Out | Should -Match "Tests Passed: 1, Failed: 0, Skipped: 2,"
        # The warning wraps at the console width, so match it with white space flattened
        $Flat = $Run.Out -replace "\s+", " "
        $Flat | Should -Match "Skipped: OZO\.Test\.Runner\.is skipped \(no reason given\)"
        $Flat | Should -Match "Skipped: OZO\.Test\.Runner\.is skipped in its body \(no reason given\)"
        $Run.Out | Should -Match "(?m)^Skipped tests: 2\s*$"
        $Run.Code | Should -Be 0
    }
}

Describe "Invoke-UnitTests.ps1 -Path" {
    BeforeAll {
        # Small test files; every name starts with OZO.Test.Runner, which no real test has
        $script:Passing = 'Describe "OZO.Test.Runner.Passing" { It "passes" { 1 | Should -Be 1 } }'
        $script:Failing = 'Describe "OZO.Test.Runner.Failing" { It "fails" { 1 | Should -Be 0 } }'
        $script:Failing256 = 'Describe "OZO.Test.Runner.Failing" { It "fails <_>" -ForEach @(1..256) { $_ | Should -Be 0 }; It "is skipped" -Skip { } }'
    }
    It "runs only the file given, not the Unit folder, and exits 0 when it passes" {
        $Run = Invoke-RunnerCopy -Case "PathFile" -TestFileText $script:Failing -OtherFiles @{ "Other\Only.Tests.ps1" = $script:Passing; "Other\Beside.Tests.ps1" = $script:Failing } -PathBelowTests "Other\Only.Tests.ps1"
        $Run.Out | Should -Match "Tests Passed: 1, Failed: 0, Skipped: 0,"
        $Run.Out | Should -Not -Match "OZO\.Test\.Runner\.Failing"
        $Run.Out | Should -Match "(?m)^Skipped tests: 0\s*$"
        $Run.Code | Should -Be 0
    }
    It "runs every test file in the folder given, not the Unit folder" {
        $Run = Invoke-RunnerCopy -Case "PathFolder" -TestFileText $script:Failing -OtherFiles @{ "Other\One.Tests.ps1" = $script:Passing; "Other\Two.Tests.ps1" = $script:Passing } -PathBelowTests "Other"
        $Run.Out | Should -Match "Tests Passed: 2, Failed: 0, Skipped: 0,"
        $Run.Code | Should -Be 0
    }
    It "exits 1, not the number of failures, and states the numbers of failed and skipped tests, when 256 tests fail in the file given, though the Unit folder passes" {
        # Pester's own Run.Exit would end this run with 256, which a shell that keeps only the low eight bits of an exit code reads as 0
        $Run = Invoke-RunnerCopy -Case "PathFail256" -TestFileText $script:Passing -OtherFiles @{ "Other\Only.Tests.ps1" = $script:Failing256 } -PathBelowTests "Other\Only.Tests.ps1"
        $Run.Out | Should -Match "Tests Passed: 0, Failed: 256, Skipped: 1,"
        $Run.Out | Should -Match "(?m)^Failed: 256 test\(s\), 0 test file\(s\), 0 setup block\(s\)\s*$"
        $Run.Out | Should -Match "(?m)^Skipped tests: 1\s*$"
        $Run.Code | Should -Be 1
    }
    It "exits 1 when the path given <What>, though the Unit folder passes" -ForEach @(
        @{ What = "doesn't exist"; Below = "Other\Missing.Tests.ps1" }
        @{ What = "is a folder with no test file"; Below = "Other\Empty" }
    ) {
        $Run = Invoke-RunnerCopy -Case ("PathNone" + $Below.Length) -TestFileText $script:Passing -OtherFiles @{ "Other\Empty\Notes.txt" = "OZO.Test.Runner" } -PathBelowTests $Below
        # Pester itself says why; the runner doesn't fall back to the Unit folder
        ($Run.Out -replace "\s+", " ") | Should -Match "No test files were found"
        $Run.Out | Should -Not -Match "Tests Passed:"
        $Run.Code | Should -Be 1
    }
}
