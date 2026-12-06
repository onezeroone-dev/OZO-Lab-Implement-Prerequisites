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
  `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1`
  and `pwsh -NoProfile -NonInteractive -File .\Tests\Invoke-UnitTests.ps1`.
  **Verified** 2026-12-05: 308/308 on all three, exit 0 (Pshelly; Commela
  and Lawra reran the first two after their edits). The tests strip
  `#Requires` and mock every OZO function. Contesta hasn't audited them yet.
- `Tests/Unit/Script.Tests.ps1` reads the comment-based help, so run the
  suite after any change to the help, even a documentation-only one.
- **Live tests** (opt-in, never run yet): `Tests\Live\Live.Tests.ps1`, 11
  tests. They need an elevated shell, OZO 1.8.0 (dot-sourcing the script
  hits `#Requires`) and `OZO_LIVE_TESTS=1`. The folder, ownership and
  junction tests run alone with
  `Invoke-Pester -Path .\Tests\Live -Tag Live -Output Detailed`; the two
  ADK tests are skipped unless the ADK and WDK installer paths are given
  (README "Running the tests").
- Lint: `Invoke-ScriptAnalyzer -Path . -Recurse -Settings .\PSScriptAnalyzerSettings.psd1`:
  0 findings. **Verified** 2026-12-05 (PSScriptAnalyzer 1.25.0).
- Local tooling on ZA-XPS-8940: Pester 6.2.0, PSScriptAnalyzer 1.25.0,
  OZO 1.8.0, OZOLogger 1.1.0. **Verified** 2026-12-05.
- A real run downloads several GB, installs the ADK, enables Hyper-V and
  creates `C:\ozo-lab`. Don't run it on the workstation as a test.
  **Inferred** from the code.

## Architecture and key facts

- Version 1.0.0. `#Requires -Version 5.1`, OZO 1.8.0, OZOLogger 1.1.0,
  `-RunAsAdministrator` (`ozo-lab-implement-prerequisites.ps1:1-3`).
  **Verified**.
- **Release pin:** `-LabReleaseCommit` defaults to `SET-AT-RELEASE`
  (`:135-136`, `# RELEASE STEP:` comment). Until it's replaced with the
  OZO-Lab v2.0.0 commit SHA, every real `-Customization` run fails at
  LabResources, on purpose (D13). **Verified** (reading).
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
- **Write-up links:** the help and the printed next steps point to
  `https://onezeroone.dev/ozo-lab-part-*`. The human renamed every post on
  2026-12-05, and the old URLs give 301. **Verified** 2026-12-05 (the
  consultant, with curl).

## Pitfalls and fixes

- **5.1 class parse:** naming `[System.IO.FileSystemAclExtensions]` in a
  class body makes Windows PowerShell 5.1 refuse the whole script at parse
  time. Look the type up by name at run time (`-as [Type]`). **Verified**
  2026-12-05: Pshelly's first draft of D failed on 5.1 only. Always run the
  5.1 suite.
- **Junction cleanup on 5.1:** `Remove-Item -Recurse` can delete a
  junction's target. Remove junctions non-recursively first (the Live
  AfterAll does). **Inferred** (well-known 5.1 behaviour).
- **5.1 `Get-ChildItem -Recurse` follows junctions**; PowerShell 7 doesn't.
  The reparse-point walk is protected on 5.1 only by stopping at the first
  match (`Select-Object -First 1`). **Inferred** (PaulBlart, from memory).
- **Slow downloads under 5.1:** the progress bar slows `Invoke-WebRequest`
  badly, so the script sets `$ProgressPreference = "SilentlyContinue"`
  (`:1836`). **Verified** (reading).
- **Scripted edits:** a backslash escape in a scripted replace twice put a
  stray control character into a file on 2026-12-05 (a BEL in a test, and a
  mangled `\10` in the ADK path). Both were caught and fixed. After a
  scripted edit, scan for control characters. **Verified**.

## Hypotheses to test

- Windows applies the owner in the security descriptor at creation, so a
  new folder is owned by Administrators. If so, drop `CurrentUserSid` from
  the post-check (`:1720`). **Hypothesis**: Live test `:72`, elevated.
- A DISM image left mounted under `Mount` shows real junctions, which is
  why `Mount` isn't searched. **Hypothesis** (Pshelly is confident; not seen
  on a real mount).
