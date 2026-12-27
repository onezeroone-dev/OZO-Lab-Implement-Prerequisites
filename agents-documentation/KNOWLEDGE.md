# Knowledge

Labels: **Verified** (observed or tested, with evidence) · **Inferred**
(reasoned, not tested) · **Hypothesis** (to be tested)

Rewritten 2026-12-05: the 1.1.0-era notes (the `Main` class, its line
numbers, the infinite ADK wait and the other old pitfalls) described the
script this repo was seeded from, and were all fixed by the 1.0.0 rewrite.
They're in git history if needed.

## Environment and commands

- **Unit tests** (unelevated), from the repo root:
  `pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1`,
  `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1`,
  `pwsh -NoProfile -NonInteractive -File .\Tests\Invoke-UnitTests.ps1`
  and `powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1`.
  **Verified** 2026-12-08 (Pshelly): with RSAT's ServerManager installed,
  pwsh 7 loads `Install-WindowsFeature` through the Windows PowerShell
  compatibility proxy, so the doubles mock the real (non-advanced) proxy
  instead of a stub; the "installation throws" test's mock now stops
  explicitly.
  **Verified** 2026-12-05: 308/308 on all three, exit 0 (Pshelly; Commela
  and Lawra reran the first two after their edits). The tests strip
  `#Requires` and mock every OZO function. After Contesta's audit fixes
  (Pshelly, 2026-12-05): still 308/308 on all three, exit 0. After the
  follow-ups from Contesta's notes (Pshelly, 2026-12-05): still 308/308 on
  all three and on 5.1 `-NonInteractive`, exit 0. The runner now writes a warning naming each skipped test and its reason; skips don't change the exit code. After `.EXTERNALMODULEDEPENDENCIES` was emptied and its test added (Pshelly, 2026-12-05): 309/309 on pwsh 7, 5.1 (call operator) and pwsh 7 `-NonInteractive`, exit 0; PSSA 0; `Test-ScriptFileInfo` passes. **Verified** 2026-12-10 (Pshelly, after Contesta's findings): 446/446 on 7 and 5.1, exit 0; PSSA 0. **Verified** 2026-12-25 (Pshelly, licence tests added): 508 tests, 506 passed and 2 skipped (the by-design 5.1 RQ4 refusal cases) on 7 and 5.1, exit 0; PSSA 0. **Verified** 2026-12-26 (Pshelly, 1.0.5, exact module versions): 531 tests, 522 passed and 9 skipped on 7 and 5.1, exit 0; PSSA 0. The 9 skips are the 5.1 RQ4 refusal cases, because this host has OZO 1.11.0, OZOFiles 1.4.0 and OZOLogger 1.2.1 in `C:\Program Files\WindowsPowerShell\Modules`, which a 5.1 child always searches; on a host without them there, they run. **Verified** 2026-12-26 (Pshelly, after Contesta's low findings; tests only): 566 tests, 557 passed and 9 skipped (the same nine) on 7 and 64-bit 5.1, exit 0; PSSA 0 (7). **Verified** 2026-12-26 (Pshelly, the OZOLogger pin moved to 1.2.2, D36): 566 tests, 560 passed and 6 skipped on 7 and 64-bit 5.1, exit 0; 183 passed, 0 skipped from 32-bit 5.1, exit 0; PSSA 0. Six skips, not nine, because this host has OZOLogger 1.2.1 installed and not 1.2.2: the three 5.1 RQ4 OZOLogger cases now run (and pass), and the six OZO and OZOFiles ones still skip. Once OZOLogger 1.2.2 is installed for all users here, it is nine again.
- **The runner exits 0 or 1, never the failure count (D37, 2026-12-26).** Until then it exited with max(1, failed tests + failed containers + failed blocks), which Git Bash reads modulo 256: with the old exit line, 256 failing tests gave `$LASTEXITCODE` 256 in PowerShell and `$?` 0 in Git Bash (**Verified**, scratch copy, 7), and Git Bash is how agents start the 5.1 run. On a failed run it now writes `Failed: <n> test(s), <n> test file(s), <n> setup block(s)` (also with `-Output None`), and in every run `Skipped tests: <n>`, both on the information stream, which a `-File` child prints. **Every recorded run should state the skip count.** `Tests/Unit/Runner.Tests.ps1` (7 tests then, 13 since `-Path`; about a minute) runs a copy of the runner, with a Unit folder of its own in the TestDrive, as a `-File` child of the running edition: 3 and 256 failures, `-Output None`, a file that can't load and a failed `BeforeAll` give 1; a pass, with and without a skip, gives 0. With the old exit line four of the seven fail on 7 and 5.1 ("Expected 1, but got 256", "got 3", "got 2" twice; **Verified** in a scratch copy). **The runner has `-Path` (2026-12-26, after the release of 1.0.5; Contesta's finding 1): one test file or folder, as OZO-Lab-Customize-ISOs' runner has; without it the run is the `Tests\Unit` folder, as before.** It still has no `-ExpectedSkipped`. The 32-bit run below goes through it, so that run exits 0 or 1 too. **Never run a test file with Pester's `Run.Exit`:** it exits with the failure count, and from 32-bit 5.1 with 256 failing tests Git Bash read `$?` as 0 (**Verified**: Contesta's E3, and Pshelly again in a scratch copy, where the runner with `-Path` on the same file gave 1). `-Path` takes one path: under `-File` a comma list arrives as one string. A path that doesn't exist, or a folder with no test file, exits 1 (Pester writes "No test files were found" and returns nothing, and the runner treats no result as a failed run). Six tests in `Runner.Tests.ps1` cover `-Path` and a skip with no reason (`-Skip`, and `Set-ItResult -Skipped` without `-Because`: "(no reason given)"). **Verified** in a scratch copy on 7: against the runner as released five of the 13 fail (no `-Path`); and five mutants each fail 1 to 8: no "no reason given" text (1), the `-replace` without its `|$` (1), `-Path` ignored (5), no default folder (8), no result read as a pass (2). **Verified** 2026-12-26 (Pshelly, after this change): 573 tests, 567 passed and 6 skipped (the same six as above), exit 0, on 7 and 64-bit 5.1; 190 passed, 0 skipped, exit 0 from 32-bit 5.1 with `.\Tests\Unit\Runner.Tests.ps1` added to the command below; PSSA 0. Contesta's official run confirmed these counts the same day (`~/Git/Orchestrator/claude/reviews/2026-12-26-contesta-ozo-lab-implement-prerequisites-1.0.5-pin-1.2.2.md`). **Verified** 2026-12-26 (Pshelly, after `-Path` and its tests; tests only, the script is as released): 579 tests, 573 passed and 6 skipped (the same six), exit 0, on 7 and 64-bit 5.1; 196 passed, 0 skipped, exit 0 from 32-bit 5.1 with the command below (67, 116 and 13); PSSA 0. Contesta's official run confirmed these counts the same day (`~/Git/Orchestrator/claude/reviews/2026-12-26-contesta-ozo-lab-implement-prerequisites-post-1.0.5-test-fixes.md`).
- **The nine 5.1 refusal cases (RQ4) run from 32-bit Windows PowerShell 5.1** on a host that has the pins installed for all users: its child is 32-bit too and searches `C:\Program Files (x86)\WindowsPowerShell\Modules`, which holds no OZO module here. Only `Requires.Tests.ps1`, `Script.Tests.ps1` and `Runner.Tests.ps1`; the whole suite isn't a 32-bit suite: 17 tests in `Prerequisites.Tests.ps1` fail that way (366 pass). **Cause, Verified 2026-12-26 (Pshelly):** 32-bit Windows PowerShell on 64-bit Windows has no `Microsoft.PowerShell.LocalAccounts` module (`Get-Module -ListAvailable` finds none; `Get-LocalUser`, `Get-LocalGroup`, `Add-LocalGroupMember` and `Get-LocalGroupMember` aren't commands there). The doubles stub and mock the other three, but `Get-LocalUser` is the one command the suite calls for real (`TestLocalGroup` in the script, reached through `ResolveAccount`), so there it throws CommandNotFoundException, `ResolveAccount`'s `Catch` turns that into "Unable to find the account", and every test that passes `-Member` or calls `ResolveAccount` fails (13 under "-Member", 3 under "in another desktop account's Downloads folder", 1 static "resolves .\user"). So the failures are true: the script's `-Member` doesn't work from 32-bit Windows PowerShell, and says the account wasn't found. Left as it is: a `Get-LocalUser` stub and mock in `OZOTestDoubles.ps1` would turn the 17 green on a host where the script really fails, and the human decided that the script will refuse 32-bit (D38, not built yet). The three files run one at a time, because `-Path` takes one path; `&&` stops at the first run that fails, so `$?` is 0 only when all three passed, and the counts are the three "Tests Passed" lines added up. From the repo root, in Git Bash or the Bash tool:
  `env -u PSModulePath 'C:\Windows\SysWOW64\WindowsPowerShell\v1.0\powershell.exe' -NoProfile -ExecutionPolicy Bypass -File '.\Tests\Invoke-UnitTests.ps1' -Path '.\Tests\Unit\Requires.Tests.ps1' && env -u PSModulePath 'C:\Windows\SysWOW64\WindowsPowerShell\v1.0\powershell.exe' -NoProfile -ExecutionPolicy Bypass -File '.\Tests\Invoke-UnitTests.ps1' -Path '.\Tests\Unit\Script.Tests.ps1' && env -u PSModulePath 'C:\Windows\SysWOW64\WindowsPowerShell\v1.0\powershell.exe' -NoProfile -ExecutionPolicy Bypass -File '.\Tests\Invoke-UnitTests.ps1' -Path '.\Tests\Unit\Runner.Tests.ps1'`
  **Verified** 2026-12-26: 148 passed, 0 failed, 0 skipped (Contesta, her own runner); 183 passed, 0 failed, 0 skipped, exit 0 with the command as it was then (Pester called directly, with `Run.Exit`) after the 35 tests below were added (Pshelly); 196 passed (67, 116 and 13), 0 failed, 0 skipped, exit 0 with this command (Pshelly). From a 32-bit Windows PowerShell console, run the three commands one at a time, each as `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1 -Path <file>`, and read `$LASTEXITCODE` after each. The child was 32-bit; that a 64-bit 5.1 child refuses the same way is **Inferred** (same engine build).
- **The unit tests need Git and the module tags (1.0.5).** `Tests\Support\OZOTestModules.ps1` takes OZO 1.11.0, OZOLogger 1.2.2 and OZOFiles 1.4.0 from the tags `v1.11.0`, `v1.2.2` and `v1.4.0` of the module repos cloned beside this one, with `git archive` (it reads the tag; the branch and working tree there don't matter, and nothing there is changed). A missing `git.exe`, repo or tag throws, so the run fails; it never skips. Fix: `git fetch --tags` in the module repo. The modules are extracted to `%TEMP%\OZO.Test.ImplementPrerequisites.<PID>\<Name>\<Name>`, the same path for each test file in a run, and removed in each file's `AfterAll` (`Remove-OZOTestState`). When the setup itself throws, `OZOTestDoubles.ps1` stops before `Remove-OZOTestState` exists, so `OZOTestModules.ps1` removes the folder in its own `Catch` and throws the same error again (test: `Requires.Tests.ps1`, "The module setup of these tests, when it fails", a child with Git off the PATH; it fails on the helper as it was before, on 7 and 5.1). **Verified** 2026-12-26.
- **When a pin moves:** change line 2 of the script, the `.NOTES` sentence, the table at the top of `OZOTestModules.ps1` (tag and version), the literals in `Script.Tests.ps1` ("requires exactly", "names the exact module versions") and in `Requires.Tests.ps1` (RQ1, RQ4, RQ6, RQ7 and the other-version fakes, which must stay just above and below the pins). The module must be tagged first. The tests of the skip helpers ("Two skip rules", under "Architecture and key facts") need no change: they use made-up versions or read the table in `OZOTestModules.ps1`.
- **`$script:` inside a mock body or filter is the script under test's scope,** so a test's own `$script:` variable isn't set there (StrictMode throws). `$script:LabPath` only works because the script has a parameter of that name. Pass values through `Get-OZOTestState`. **Verified** 2026-12-10.
- General PowerShell and Pester pitfalls, including how to start the 5.1 run correctly, are in `~/Git/Orchestrator/claude/knowledge/powershell-pitfalls.md` (moved there 2026-12-05). Only this project's specifics stay here.
- The help-text tests match **key phrases**, not whole sentences (for example
  each refused RID). Where two words must belong together they're tied
  into one sentence with `[^.]*`: "Windows Server ... untested" in the
  description, "Entra ID
  accounts ... untested" in the -Member help, and "Hyper-V Administrators
  group ... the one running the script" in each mode's paragraph; the
  RELEASE STEP comment must sit on the line just before `[String]$LabReleaseCommit`.
  Each proven by a mutant on 2026-12-05, so a reword that keeps the meaning shouldn't break
  them; removing the promise still does (proven by mutants, 2026-12-05). The
  HelpMessage test first checks that the HelpMessage isn't empty, because an
  empty one makes the `-BeLike` pattern `"*"`.
- `Tests/Unit/Script.Tests.ps1` reads the comment-based help, so run the
  suite after any change to the help, even a documentation-only one.
- **Live tests** (opt-in, never run yet): `Tests\Live\Live.Tests.ps1`, 11
  tests. They need an elevated shell and exactly OZO 1.11.0, OZOFiles 1.4.0 and OZOLogger 1.2.2 installed (dot-sourcing the script
  hits `#Requires`; since 1.0.5 a newer version alone is refused) and `OZO_LIVE_TESTS=1`. The folder, ownership and
  junction tests run alone with
  `Invoke-Pester -Path .\Tests\Live -Tag Live -Output Detailed`; the two
  ADK tests are skipped unless the ADK and WDK installer paths are given
  (README "Running the tests").
- Lint: `Invoke-ScriptAnalyzer -Path . -Recurse -Settings .\PSScriptAnalyzerSettings.psd1`:
  0 findings. **Verified** 2026-12-05 (PSScriptAnalyzer 1.25.0).
- Local tooling on ZA-XPS-8940: Pester 6.2.0, PSScriptAnalyzer 1.25.0,
  OZO 1.9.1, OZOLogger 1.2.1. **Verified** 2026-12-10 (the modules; the
  other two 2026-12-05). 2026-12-26: OZO 1.11.0 and 1.7.0, OZOFiles 1.4.0,
  1.3.0 and 1.2.0, and OZOLogger 1.2.1, all in
  `C:\Program Files\WindowsPowerShell\Modules`; none in the PowerShell 7
  folders (the human was cleaning the host up that day, so check again).
- A real run downloads several GB, installs the ADK, enables Hyper-V and
  creates `C:\ozo-lab`. Don't run it on the workstation as a test.
  **Inferred** from the code.

## Architecture and key facts

- Version 1.0.5 (`.VERSION`, line 6; not yet released). `#Requires -Version 5.1`, then exactly OZO 1.11.0,
  OZOLogger 1.2.2 and OZOFiles 1.4.0 by `RequiredVersion`, in that order, then `-RunAsAdministrator`
  (`ozo-lab-implement-prerequisites.ps1:1-3`). **Verified** 2026-12-26 (Pshelly; the logger pin moved from 1.2.1 to 1.2.2 the same day, D36). 1.0.1 to 1.0.4 required
  OZO 1.10.0, OZOFiles 1.3.0 and OZOLogger 1.2.1 as minimums. OZOLogger comes before OZOFiles on purpose:
  OZOFiles 1.4.0 requires OZOLogger 1.1.0 or later, which the logger already loaded meets, so no second
  logger is loaded (RQ6 and RQ7 fail with the old order: four modules loaded, not three). A host with only a
  newer or older version is refused before the script starts, exit 1; 5.1's message names the module but no
  version (`powershell-pitfalls.md`, the `RequiredVersion` entries). Decision: the OZO Lab plan
  `~/Git/Orchestrator/claude/plans/ozo-lab-exact-module-versions-plan-1.md`.
- **Shared functions (1.0.1, consolidation Phase 2, D31):** downloads go
  through `Save-OZODownload` (User-Agent `ozo-lab-implement-prerequisites/<ver>`,
  the class's `UserAgent` property; bump it with `.VERSION`); the desktop
  account, its *Downloads* folder and account names through
  `Get-OZODesktopUserSid`, `Get-OZOUserDownloadsPath` and
  `Resolve-OZOAccountName`; admin-only folders through
  `New-OZODirectoryWithSecurity` + `New-OZOAdminOnlyDirectorySecurity` and
  `Test-OZOAdminOnlyAcl`; the ADK signer through `Test-OZOMicrosoftSignature`
  (the product-name check stays local); the pending-restart warning through
  `Get-OZOPendingReboot`, filtered to the CBS and Windows Update signals;
  the check for links above a new `-LabPath`, before the download, through
  `Get-OZOReparsePoint -Ancestors` (`TestLabParentLinks`, PaulBlart L1).
  To make `New-OZODirectoryWithSecurity` fail for one path in a test, mock
  it without a filter and pass every other path to the real function,
  captured first with `Get-Command -Module OZOFiles`: a filtered mock has
  no fallthrough, `$PSBoundParameters` is empty in a mock body, and
  `OZOFiles\New-OZODirectoryWithSecurity` reaches the mock again (call
  depth overflow).
- **Unit tests and the modules:** the suite loads the exact OZO, OZOLogger and
  OZOFiles from their Git tags (`Tests\Support\OZOTestModules.ps1`; see
  "Environment and commands") and never a working tree, an installed copy or
  the Gallery. This replaces rule 4 of `automated-testing.md` here (read the
  version from the dependency's manifest): the script now pins exact versions,
  so the tests state them. Commands called
  *inside* a module function (`Get-CimInstance`, `Invoke-CimMethod`,
  `Get-AuthenticodeSignature`) are mocked with `-ModuleName OZO`, and
  `Should -Invoke` needs the same. The signature mock returns a real
  in-memory certificate (`Get-OZOTestCertificate`), because
  `Test-OZOMicrosoftSignature` reads the encoded names.
- **`Requires.Tests.ps1`** runs a stubbed copy of the script in a 5.1 and a 7
  `-File` child. RQ1 to RQ3 and RQ5: the exact modules load from the tests'
  folders and the exit codes 0, 3010 and 1 survive (real OZO and OZOFiles, a
  fake OZOLogger 1.2.2 that prints, so no event is written). RQ6: fakes one
  version newer, first in the module path, aren't loaded. RQ7: a five-line
  script with the script's own first two lines and the three real modules
  keeps exit codes 1 and 3010. RQ4: nine refusals per edition (only newer,
  only older, absent, for each module). **Verified** 2026-12-26: against
  1.0.4's `#Requires` line, RQ6 and RQ7 fail on both editions and all nine
  RQ4 cases fail on 7 (15 failures; e.g. "only the newer 1.11.1": the script
  ran). With the exact versions in the old order, RQ6 and RQ7 fail
  ("Expected 3, but got 4").
- **Two skip rules in `Requires.Tests.ps1`, both asked of the child, never
  guessed** (`Get-ChildModuleView`): an RQ4 case skips only when exactly the
  pinned version of that module is installed where the child finds it (any
  other installed version is refused too, so the test runs); the other tests
  skip only when an exact copy sits in a folder the child searches *before*
  the tests' folders, because it would be loaded instead. A 5.1 child puts
  Program Files after the given folders, so there the second rule never
  fires and the first one does on any host with the pins installed for all
  users. A 7 child puts its user and Program Files folders first.
  The 5.1 refusal assertions (RQ4) skip in the documented runs on this host,
  and have run and passed from 32-bit Windows PowerShell 5.1, with the real
  module names and the script's own line 2 ("Environment and commands" has
  the command; the message wraps at the console width, so the test matches
  it with white space flattened). **Verified** 2026-12-26 (Contesta, then
  Pshelly).
  Both rules' helpers (`Test-OwnFolder`, `Get-ExactCopyElsewhere`,
  `Get-ExactCopyAhead`) take a view object, and the second `Describe` in
  `Requires.Tests.ps1` tests them with made-up views (34 tests, no child
  process): a skip happens only for exactly the pinned version, of that
  module, outside the TestDrive and the extracted-tags folder, and for the
  second rule only in a folder searched before the tests' own; no own
  folder in the child's path throws. **Verified** 2026-12-26 (Pshelly): ten
  mutants of the helpers, Contesta's IP105-T2 among them, each fail 1 to 10
  of those tests; before, T2 stayed green.
- **Release pin:** `-LabReleaseCommit` defaults to the OZO-Lab v2.1.0 tag's
  full commit SHA, `5cdc0b7cb2ac81e01b386aa09974b8e19b5c6605` (pinned
  2026-12-19 for 1.0.2; v2.0.0's `fa926cf` from 2026-12-13 to 1.0.1;
  `# RELEASE STEP:` comment in the `Param` block). A non-hex
  value such as the old placeholder `SET-AT-RELEASE` still makes
  LabResources fail, on purpose (D13). For a new OZO-Lab release, change
  `-LabReleaseUri` and the SHA together, with their default assertions in
  `Tests/Unit/Script.Tests.ps1`. **Verified** (the consultant, 2026-12-19:
  `gh api repos/onezeroone-dev/OZO-Lab/git/ref/tags/v2.1.0` returns that SHA).
- **Downloads (D15):** the ADK installer, the release zip and the
  evaluation ISOs are downloaded as `.partial` files and renamed with
  `[System.IO.File]::Move`, which fails rather than nesting if a folder has
  the target's name. The installer and the zip always go to the admin-only
  temp folder `%TEMP%\ozo-lab-<guid>`, which is created with its ACL in one
  call (`NewDirectoryWithSecurity`). They're checked and used there. A path
  given with `-WinAdkPath` or `-LabZipPath` only receives a copy
  (`SaveOperatorCopy`), which the script never reads. **Verified** by the
  unit suite (mocked).
- **Lab folder (D12, amended):** the release is staged beside
  `C:\ozo-lab`, given Administrators as owner, then moved with
  `[System.IO.Directory]::Move`. That move fails if the folder appeared
  during the download (PaulBlart's A). An existing folder is refused if it
  is or holds a reparse point (`Mount` is checked but not searched), isn't
  owned by Administrators or SYSTEM, or other accounts can change it. Its
  permissions are never tightened. **Verified** by the unit suite (real
  junctions in TestDrive); ownership is untested on a real disk until Live
  runs.
- **Exit codes:** 0 all satisfied, 3010 restart needed, 1 any failure.
  `Run()` has a final Catch: an unexpected error becomes a Failed step
  named `Unexpected`, and the run still writes the Summary and exits 1.
  **Verified** (unit tests).
  An exception that escapes `Run()` itself (its first and last `ozoLogger.Write`
  sit outside its `Try`), the constructor or a static helper is caught in `# MAIN`
  (1.0.3): results recorded so far are written, then `$global:LASTEXITCODE = 1`
  and `$PSCmdlet.ThrowTerminatingError($_)`. See Pitfalls.
- **ADK link:** `go.microsoft.com/fwlink/?linkid=2128854` (the old default)
  now serves the WDK (`wdksetup.exe`). `linkid=2289980` serves ADK
  10.1.26100.9457: `adksetup.exe`, signature Valid, CN/O=Microsoft
  Corporation, issuer "Microsoft Windows Code Signing PCA 2024", ProductName
  "Windows Assessment and Deployment Kit". **Verified** 2026-12-05 by
  Pshelly on real downloads. The script checks all three before running the
  installer.
- **ADK licence terms** appear only in the installer, not on Microsoft's
  download page. **Verified** 2026-12-05 by Lawra. The installed copy is at
  `C:\Program Files (x86)\Windows Kits\10\Assessment and Deployment Kit\Docs\Eula\`.
  They forbid sharing or distributing the ADK, so a kept `-WinAdkPath` copy
  is for the operator's own use.
- **Evaluation ISO pins:** SHA-256 defaults computed from the copies in
  `C:\ozo-ad-lab\ISO` on `ZA-XPS-8940`, not from a Microsoft-published hash.
  Existing ISOs are hashed on every run (about a minute each). Check them
  against fresh downloads on rebuild day. **Inferred**.
- **Linux ISO pins (2026-12-09):** `-LinuxISOs`' hashes must equal the ones
  `ozo-lab-customize-isos.ps1` (OZO-Lab-Customize-ISOs) pins; change both
  together. Both first URIs answer (HEAD, **Verified** 2026-12-09); the archive
  URIs are 404 until the distributions archive these versions, but the same
  patterns work for AlmaLinux 10.0 to 10.2 and Debian 13.7.0 (**Verified**).
- **One list of Builds folders:** `[OZOLabPrerequisites]::BuildFolders` feeds
  both `TestLabAcl` and `SetLabLayout`. `GetMissingLabItems` keeps its own
  list on purpose: older lab folders lack the Linux ones.
- **Tests with the default `-CustomISOPaths`** must point `$Env:UserProfile`
  at the TestDrive, or they read the real Downloads folder. For another
  desktop account, set `Profiles[<SID>]` in the fake host (`Get-OZOTestState`).
- **Write-up links:** the help and the printed next steps point to
  `https://onezeroone.dev/ozo-lab-part-*`. The human renamed every post on
  2026-12-05, and the old URLs give 301. **Verified** 2026-12-05 (the
  consultant, with curl).

## Pitfalls and fixes

The general pitfalls first found here (5.1 class parse, junctions on 5.1,
slow `Invoke-WebRequest`) are in
`~/Git/Orchestrator/claude/knowledge/powershell-pitfalls.md`, and the rule
to scan for control characters after a scripted edit is in the global
`CLAUDE.md`. How they apply here:

- **Never pass `-Confirm` to `Expand-Archive`, not even `-Confirm:$false`** (D32):
  Windows PowerShell 5.1's Archive module then asks before creating each
  folder. Without it, `Expand-Archive` can still ask once, for the zip, when
  the global `$ConfirmPreference` is Medium or Low (D32, *Left as is*); a
  normal elevated run never asks. `Script.Tests.ps1` runs the script's own `Expand-Archive` line in a
  `-NonInteractive` 5.1 child, and the test double throws if `-Confirm` is
  bound. General rule: `~/Git/Orchestrator/claude/knowledge/powershell-pitfalls.md`.
  **Verified** 2026-12-19.
- **`# MAIN` is a `Try`/`Catch` (1.0.3):** a .NET or method exception escaping
  `[OZOLabPrerequisites]::new()`, `Run()` or a static helper at script level is only
  statement-terminating, so 1.0.2 printed the error and exited 0 (general rule:
  powershell-pitfalls.md, "An exception that escapes a class constructor").
  Keep anything new that can throw inside that `Try`. Tests: `Requires.Tests.ps1`
  RQ5 (a `-File` child of each edition with a fake OZOLogger whose `Write` throws
  for "Process starting"; an in-process test can't see the exit-0) and three
  in-process tests in `Prerequisites.Tests.ps1` ("escapes the runner" before and
  after the steps; `New-OZOLogger` returning `$null`, a method call on null).
  The in-process `Should -Throw` passes on 1.0.2 too; only `$LASTEXITCODE` tells
  them apart. **Verified** 2026-12-19 (Pshelly): all five failed on 1.0.2 (RQ5
  "Expected 1, but got 0" on 5.1 and 7; in-process "Expected 1, but got -999",
  the `exit` never ran), and pass on 1.0.3.
- The ACL extension type is looked up at run time (`-as [Type]`), because
  Pshelly's first draft of D failed on 5.1 only. **Verified** 2026-12-05.
- The Live AfterAll removes junctions non-recursively first, and the
  reparse-point walk stops at the first match (`Select-Object -First 1`),
  which is its only protection on 5.1. **Inferred**.
- The script sets `$ProgressPreference = "SilentlyContinue"` (in `# MAIN`).
  **Verified** (reading).

## Hypotheses to test

- Windows applies the owner in the security descriptor at creation, so a
  new folder is owned by Administrators. If so, drop `CurrentUserSid` from
  the post-check (in `NewSecureDirectory`). **Hypothesis**: Live test `:72`, elevated.
- A DISM image left mounted under `Mount` shows real junctions, which is
  why `Mount` isn't searched. **Hypothesis** (Pshelly is confident; not seen
  on a real mount).

## Build test with a hand-filled lab folder

- **An existing lab folder skips the download.** If `-LabPath` (default
  `C:\ozo-lab`) exists, `-Customization` checks only that it's complete and
  admin-only, and never downloads or checks the commit pin
  (`StepLabResources`). Complete means
  `Builds\Windows Client`, `Builds\Windows Server`, `WIM\Windows Client`,
  `WIM\Windows Server` and `ISO` exist (`GetMissingLabItems`). A missing
  `Mount` alone isn't a failure (D19, 2026-12-07): after the folder passes
  the admin-only checks, the script creates `Mount` with the admin-only ACL,
  makes Administrators its owner and reports "created Mount" (`NewLabMount`).
  Admin-only means owned by Administrators or SYSTEM, no other account has
  access, and no junctions or symbolic links (`TestLabAcl`). The download
  path itself creates `ISO` and `Mount` and sets Administrators as owner.
  **Verified** on the real host in the build test, 2026-12-07: "LabResources:
  Changed. 'C:\ozo-lab' is complete and restricted to administrators; created
  Mount.", then both evaluation ISOs downloaded and matched their pins, and a
  rerun came back all Satisfied, re-checking both ISO hashes. A plain
  Explorer copy of the repo was refused: "it isn't owned by Administrators or
  SYSTEM" (also **Verified**). Found in the build test: `git archive` leaves out `Mount`,
  because Git doesn't store empty folders (OZO-Lab tracks `ISO/.gitinclude`).
- **Commands** (elevated PowerShell on `ZA-XPS-8940`; the human chose this for
  the pre-release build test, global OVERVIEW.md). `git archive` makes the
  same tree as GitHub's release zipball, from the committed `development`
  branch. Remove any earlier `C:\ozo-lab` first.
- **The first version of these commands broke the build** (2026-12-07). Its
  second `icacls` line ended in `/T`. That passed the script's check (which
  reads only the root's ACL), but Customize-ISOs' oscdimg then failed even
  elevated: `ERROR: Failure getting file information for file
  "\\?\C:\ozo-lab\Builds\Windows Client\Autounattend.xml"`, `Error 5: Access is
  denied`. **Verified** cause: `icacls` on that file listed no ACEs at all
  (an empty DACL), so nobody could read it. With `/T`, `/inheritance:r`
  stripped every extracted file's inherited ACEs. Files the script copied in
  later inherited normally. **Fix:** no `/T` on that line; the children hold
  only inherited ACEs, so they take the root's new ones. **Inferred** that
  icacls propagates them; the last command below checks it. To repair an
  existing folder instead: `icacls "C:\ozo-lab\*" /reset /T /C` (never
  `/reset` the root itself, which would inherit from `C:\` again). The
  commands below now avoid the problem by setting permissions before extracting.

- **The fixed version then locked the human out of `C:\ozo-lab` in File Explorer**
  (2026-12-10). It gave access only to Administrators and SYSTEM, and the
  operator's read access comes from the script (`SetLabLayout`), which didn't
  get that far. So the commands now set the owner and permissions on the empty
  folder before extracting, including the operator's read access, the same
  entry the script gives the root (`icacls` RX is `ReadRights`, 0x1200A9:
  **Verified** on a scratch folder). Everything extracted inherits it.
  Replace `<COMPUTER>\<operator>` with the account the script will run for
  (`-Member`, or the one running it): another account is refused.
- **What stopped the script that time:** an elevated 5.1 run "hung" without
  ever logging "Process starting". Cause unknown. A rerun worked: LabResources
  Changed, every other step Satisfied. Checking the existing ISOs' hashes
  (13 GB) takes minutes, with one line per ISO, so a quiet run after
  "Process starting" isn't a hang. (**Verified**, the human's run.)

  ```powershell
  # Edit this: the account the script will run for
  $Operator = "<COMPUTER>\<operator>"
  $Src = "$HOME\Git\Orchestrator\OZO-Lab"
  $Zip = Join-Path $Env:TEMP "ozo-lab-development.zip"
  git -C $Src archive --format=zip --output=$Zip development
  # Create the empty folder and set its owner and permissions first, so everything extracted inherits them
  New-Item -ItemType Directory -Path "C:\ozo-lab" -ErrorAction Stop
  icacls "C:\ozo-lab" /setowner "*S-1-5-32-544"
  # Never add /T here: it would strip the inherited ACEs from every file (empty DACL)
  icacls "C:\ozo-lab" /inheritance:r /grant:r "*S-1-5-32-544:(OI)(CI)F" "*S-1-5-18:(OI)(CI)F" "${Operator}:(OI)(CI)RX"
  Expand-Archive -LiteralPath $Zip -DestinationPath "C:\ozo-lab"
  # ISO normally comes with the release; Mount is optional, the script creates it (D19)
  New-Item -ItemType Directory -Path "C:\ozo-lab\ISO" -Force
  # Extracted files may be owned by the account that ran this
  icacls "C:\ozo-lab" /setowner "*S-1-5-32-544" /T /C
  # Check: should list BUILTIN\Administrators:(I)(F), NT AUTHORITY\SYSTEM:(I)(F) and the operator:(I)(RX)
  icacls "C:\ozo-lab\Builds\Windows Client\Autounattend.xml"
  ```

## File Explorer's New menu (2026-12-07)

- **Verified** (Pshelly, unelevated probe on 7 and 5.1, scratch folder with a protected ACL: own SID ReadAndExecute+Synchronize (CI,OI) plus a folder-only entry): opening the folder with `CreateFileW(FILE_GENERIC_WRITE = 0x120116, FILE_FLAG_BACKUP_SEMANTICS)` fails with error 5 when the folder-only entry is 0x6, and succeeds when it is 0x116.
- **Inferred** that Explorer's New menu checks for that generic write access (or those four write rights) on the folder: a Super User answer says a populated New menu needs all four write permissions (create files/write data, create folders/append data, write attributes, write extended attributes); no Microsoft documentation found. **Verified in Explorer** (the human, 2026-12-08): after rerunning `-Customization` on the existing `C:\ozo-lab`, New in `Builds\Windows Client` offers file types.
- Tests: .NET adds Synchronize (0x100000) to every Allow entry it builds, so compare a self grant with Synchronize masked off.

## Security fixes (D21, 2026-12-07)

- `Tests/Unit/Download.Tests.ps1` loads `Copy-OZOLabStream`, `New-OZOLabHttpClient` and `Save-OZOLabDownload` from the script's AST (the other suites mock `Save-OZOLabDownload`), and mocks `New-OZOLabHttpClient` with a fake client whose `GetAsync` returns `Task.FromResult`. Against the old script the file fails whole (no `New-OZOLabHttpClient`). **Verified**.
- The fake explorer.exe now carries `ExecutablePath`; `OZOTestState.Explorers` lists several, each with `OwnerSid`, which the `GetOwnerSid` mock returns. **Verified** (suite).
- The F1 tests use a real hard link and a real junction in the TestDrive (both work unelevated); `Set-Acl` stays mocked. **Verified**.
- Cross-volume `File.Move` (temp on C:, `-WinAdkPath` on another drive) copies and deletes; the copy then likely inherits the destination's ACL rather than keeping the protected one. **Inferred**, not tested.

## Operator access (D20, built 2026-12-07 in worktree `operator-access`)

- **Test doubles:** the fake `Set-Acl` now records each access list in `OZOTestState.Acls` (keyed by path, with the staging `.xxxxxxxx.partial` segment stripped, because `Directory.Move` keeps ACLs) and the fake `Get-Acl` returns it, so reruns see the migrated layout. Tests that set `.Acl` after a first run must `.Acls.Clear()` first. Downloads go through `Save-OZOLabDownload`, which the doubles mock instead of `Invoke-WebRequest`. **Verified** (suite).
- **Propagation of the operator ACEs to existing children** relies on `Set-Acl` (SetNamedSecurityInfo) propagating inheritable ACEs. **Inferred**; the new Live test (`gives the operator its access on a real tree`) checks it elevated. Not run yet.
- `icacls /remove:g *<SID> /T /C` removing grants on children too: **Inferred** from icacls docs, not tried.
- The new suites were run against `HEAD`'s script: 89 of 344 fail (most because the old `Invoke-WebRequest` hits the fail-closed mock), so each D20 test fails on the old code, though not every one for its own reason. **Verified** 2026-12-07.
