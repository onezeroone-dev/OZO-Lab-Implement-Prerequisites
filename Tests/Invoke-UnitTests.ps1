<#
    .SYNOPSIS
    Runs the OZO-Lab-Implement-Prerequisites unit tests.
    .DESCRIPTION
    Imports Pester 5.5 or later explicitly, because Windows PowerShell 5.1 ships with Pester 3.4, then runs every test in the Tests\Unit folder, or only the test file or folder given with -Path. The unit tests mock Hyper-V, the network commands, the downloads and OZOLogger, and take the exact OZO, OZOLogger and OZOFiles versions the script requires from the Git tags of the module repositories cloned beside this repository (so they need Git, and those tags), so they need no elevation, never use the PowerShell Gallery or an installed copy and never change the host; they must not be run in an elevated session. The opt-in tests in Tests\Live are not run. Run the script in both PowerShell 7 and Windows PowerShell 5.1.

    The script exits with 0 only when the whole run passed. Otherwise it exits with 1, whatever the number of failures, so a test file that fails to load also fails the run, and it writes one line with the numbers of failed tests, test files and setup blocks, "Failed: 3 test(s), 0 test file(s), 0 setup block(s)". It never exits with the number of failures, as it did before OZO-Lab-Implement-Prerequisites 1.0.5, because a shell that keeps only the low eight bits of an exit code, such as Git Bash, reads 256 as 0. It writes a warning naming each skipped test, with the reason given to Set-ItResult -Skipped -Because, if any, and then one line with the number of skipped tests, "Skipped tests: 6"; skipped tests don't change the exit code. It refuses to run in an elevated session, exiting with 1, so that a mock that fails to load can never change the host.
    .PARAMETER Output
    Specifies the Pester output verbosity: None, Normal, Detailed or Diagnostic. The default is Normal.
    .PARAMETER Path
    Specifies the one test file or folder to run. The default is the Tests\Unit folder beside this script. Use it to run one file, such as Tests\Unit\Requires.Tests.ps1 from 32-bit Windows PowerShell 5.1. A path that holds no test file fails the run.
    .EXAMPLE
    pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1
    Runs the unit tests in PowerShell 7.
    .EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1
    Runs the unit tests in Windows PowerShell 5.1.
    .EXAMPLE
    pwsh -NoProfile -NonInteractive -File .\Tests\Invoke-UnitTests.ps1
    Runs the unit tests in PowerShell 7 without prompts, so a prompt that gets past the test doubles fails the run instead of waiting for an answer.
    .EXAMPLE
    C:\Windows\SysWOW64\WindowsPowerShell\v1.0\powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1 -Path .\Tests\Unit\Requires.Tests.ps1
    Runs one test file in 32-bit Windows PowerShell 5.1.
#>

# Parameters
[CmdletBinding()]
Param (
    [Parameter(Mandatory = $false)][ValidateSet("None", "Normal", "Detailed", "Diagnostic")][String]$Output = "Normal",
    [Parameter(Mandatory = $false)][String]$Path = ""
)
# Determine if the session is elevated
If ((New-Object -TypeName Security.Principal.WindowsPrincipal -ArgumentList ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -eq $true) {
    # Session is elevated; refuse to run, because a mock that failed to load could then change the host
    Write-Error -Message "Run the unit tests in a session that isn't elevated. They mock every change and never need Administrator rights." -ErrorAction Continue
    exit 1
}
# Import Pester 5.5 or later; Windows PowerShell 5.1 ships with Pester 3.4
Import-Module -Name Pester -MinimumVersion 5.5.0 -ErrorAction Stop
# Determine if no test file or folder was given; the default is set here, because Windows PowerShell 5.1 leaves $PSScriptRoot empty in a parameter's default value under -File
If ([String]::IsNullOrEmpty($Path) -eq $true) {
    # None given; run every test in the Unit folder beside this script
    $Path = Join-Path -Path $PSScriptRoot -ChildPath "Unit"
}
# Configure Pester to run the tests in Path and return the result
$Configuration = New-PesterConfiguration
$Configuration.Run.Path = $Path
$Configuration.Run.PassThru = $true
$Configuration.Output.Verbosity = $Output
# Run the tests
$Result = Invoke-Pester -Configuration $Configuration
# Get the skipped tests
$SkippedTests = @($Result.Skipped | Where-Object { $null -ne $_ })
# Iterate over the skipped tests; warn about each one, so a skip is never silent, without changing the exit code
ForEach ($Test in $SkippedTests) {
    # Get the reason that Set-ItResult -Skipped -Because recorded; a test skipped with -Skip, or without -Because, records none
    $Reason = (@($Test.ErrorRecord | Where-Object { $null -ne $_ } | ForEach-Object { $_.Exception.Message -replace '^is skipped(, because |$)', '' } | Where-Object { [String]::IsNullOrWhiteSpace($_) -eq $false }) -join "; ")
    # Determine if no reason was recorded
    If ([String]::IsNullOrEmpty($Reason) -eq $true) {
        # No reason; say so
        $Reason = "no reason given"
    }
    # Warn, naming the test and the reason
    Write-Warning -Message ("Skipped: " + $Test.ExpandedPath + " (" + $Reason + ")")
}
# Report the number of skipped tests in every run, even when it is 0, so a record of the run can state it and a run that skips more than the last one shows
Write-Information -MessageData ("Skipped tests: " + $SkippedTests.Count) -InformationAction Continue
# Report the PowerShell and Pester versions in the verbose stream
Write-Verbose -Message ("PowerShell " + $PSVersionTable.PSVersion + ", Pester " + (Get-Module -Name Pester).Version)
# Determine if the run did not pass; a test file that fails to load leaves its tests uncounted, so FailedCount alone can be 0, and a path with no test file gives no result at all
If ($Result.Result -ne "Passed") {
    # Run did not pass; report the numbers of failures, which the exit code no longer carries and -Output None hides
    Write-Information -MessageData ("Failed: " + $Result.FailedCount + " test(s), " + $Result.FailedContainersCount + " test file(s), " + $Result.FailedBlocksCount + " setup block(s)") -InformationAction Continue
    # Exit with 1, never with the number of failures, because a shell that keeps only the low eight bits of an exit code would read 256 failures as 0
    exit 1
}
# Run passed; exit with 0, so the caller sees success
exit 0
