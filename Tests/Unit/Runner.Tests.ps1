# Tests of the unit-test runner itself, Tests\Invoke-UnitTests.ps1: its exit code (0 or 1, never the number of failures) and the lines that state the numbers of failures and skipped tests; each test runs a copy of the runner, with a small Unit folder of its own, as a -File child (1.0.5)
BeforeAll {
    # Refuse to run elevated, as the runner does
    If ((New-Object -TypeName Security.Principal.WindowsPrincipal -ArgumentList ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -eq $true) {
        throw "Run the unit tests in a session that isn't elevated."
    }
    $script:RunnerPath = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath "..\Invoke-UnitTests.ps1")).ProviderPath
    # The child is the edition and bitness these tests run in, so it finds the same Pester
    $script:Exe = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName

    # Copy the runner beside a Unit folder that holds only the given test file, run it as a -File child and return its output, without colour codes, and its exit code, read in PowerShell, which keeps all 32 bits of it
    Function Invoke-RunnerCopy {
        Param ([String]$Case, [String]$TestFileText, [String[]]$Arguments = @())
        $Tests = Join-Path -Path $TestDrive -ChildPath ("OZO.Test.Runner." + $Case + "\Tests")
        $null = New-Item -ItemType Directory -Path (Join-Path -Path $Tests -ChildPath "Unit") -Force
        Copy-Item -LiteralPath $script:RunnerPath -Destination $Tests
        [System.IO.File]::WriteAllText((Join-Path -Path $Tests -ChildPath "Unit\Case.Tests.ps1"), $TestFileText, [System.Text.Encoding]::ASCII)
        $global:LASTEXITCODE = -999
        # Standard error is merged so a failure shows in the output; a 5.1 child's stderr can become an ErrorRecord, so keep the preference at Continue
        $ErrorActionPreference = "Continue"
        $Lines = @(& $script:Exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path -Path $Tests -ChildPath "Invoke-UnitTests.ps1") @Arguments 2>&1 | ForEach-Object { ([String]$_) -replace '\x1b\[[0-9;]*m', '' })
        return [PSCustomObject]@{ Out = ($Lines -join "`n"); Code = $LASTEXITCODE }
    }
}

Describe "Invoke-UnitTests.ps1 exit code and counts (1.0.5)" {
    It "regression: exits 1, not the number of failures, and states the number, when <Failures> tests fail" -ForEach @(
        @{ Failures = 3 }
        @{ Failures = 256 }
    ) {
        # 256 is the number a shell that keeps only the low eight bits of an exit code read as 0, when the runner exited with the number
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
}
