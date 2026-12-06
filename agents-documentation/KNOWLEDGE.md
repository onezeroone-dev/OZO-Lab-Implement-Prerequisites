# Knowledge

Labels: **Verified** (observed or tested, with evidence) · **Inferred**
(reasoned, not tested) · **Hypothesis** (to be tested)

## Environment and commands

- **Unit tests** (unelevated), from the repo root: `pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1` and `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1`. **Verified** 2026-12-05: 201/201 on PowerShell 7.6.10 and 5.1, exit 0 (Pshelly, rerun by the consultant). The tests strip `#Requires` and mock every OZO function, so they run without OZO 1.8.0. Contesta hasn't audited them yet.
- **Live tests** (opt-in, never run yet): `Tests\Live\Live.Tests.ps1`, elevated; covers the admin-only ACL and the signature check on the real ADK and WDK installers.
- Lint: `Invoke-ScriptAnalyzer -Path . -Recurse -Settings .\PSScriptAnalyzerSettings.psd1`: 0 findings, Information included. **Verified** 2026-12-05 (Pshelly, PSScriptAnalyzer 1.25.0).
- The script parses without errors. **Verified** (2026-12-04, PowerShell parser).
- Local tooling: Pester 6.2.0, PSScriptAnalyzer 1.25.0, OZO 1.7.0, OZOLogger 1.1.0. **Verified** (2026-12-04).
- A real run downloads several GB, installs the ADK, enables Hyper-V and creates `C:\ozo-ad-lab`. Never run it on the workstation as a test. **Inferred** from the code.

## Architecture and key facts

- Version 1.1.0 (`PSScriptInfo` and CHANGELOG agree). `#Requires -Modules @{ModuleName="OZO"; ModuleVersion="1.7.0"},OZOLogger -RunAsAdministrator`; no `#Requires -Version`. **Verified**.
- All logic runs in the `Main` class constructor; the last line is `[Main]::new(...) | Out-Null`. Order: validate environment, enable feature, offer restart, add user to group, create switch and NAT, install ADK, download and extract the OZO-AD-Lab release, download ISOs. **Verified**.
- **ADK link:** `go.microsoft.com/fwlink/?linkid=2128854` (the old default) now serves the WDK (`wdksetup.exe`, ProductName "Windows Driver Kit - Windows 10.0.19041.685"). `linkid=2289980` serves ADK 10.1.26100.9457: `adksetup.exe`, signature Valid, CN/O=Microsoft Corporation, issuer "Microsoft Windows Code Signing PCA 2024", ProductName "Windows Assessment and Deployment Kit". **Verified** 2026-12-05 by Pshelly on real downloads. The script checks all three before running the installer.
- 1.0.0 download handling: everything goes to a fresh admin-only `%TEMP%\ozo-lab-<guid>` (removed in `finally`), as `.partial` files that are hash-checked then renamed; the lab release is pinned by tag (`LabReleaseUri`, `ozo-lab-implement-prerequisites.ps1:124`) and staged beside `C:\ozo-lab` before the move; evaluation ISO defaults carry SHA-256 pins computed from the copies in `C:\ozo-ad-lab\ISO` on `ZA-XPS-8940` (sizes match the URLs' Content-Length), not from a Microsoft-published hash. **Inferred** from Pshelly's report; not run for real.
- `ValidateEnvironment` deletes everything in `%TEMP%` matching `onezeroone-dev-OZO-AD-Lab*` (line 145). **Verified**.
- On success it logs a pointer to the next step; on partial failure it logs nothing summarising (lines 118-121), and it has no "Process starting/complete" messages unlike its siblings. **Verified**.
- `InstallFeature`, `RestartRequired`, `ManageLocalGroup` and `CreateVMSwitch` are near-copies of those in OZO-AD-Lab-Implement-Installation-Prerequisites. **Verified**.

## Pitfalls and fixes

- **Infinite wait:** after starting `adksetup.exe`, lines 269-271 poll every second until `oscdimg.exe` and `imgmgr.exe` exist, with no timeout. A failed or cancelled ADK install hangs the script forever. Fix: a deadline plus the installer's exit code (`Start-Process -Wait -PassThru`). **Verified** (reading).
- **Re-run trap:** `ValidateEnvironment` refuses to continue if `C:\ozo-ad-lab` exists (line 138), but the first run creates it, and the Hyper-V path tells the user to restart and "run this script again". The second run would then stop at validation. **Inferred**; confirm the intended flow with the human.
- **Hyper-V check:** `[Boolean](Get-WindowsOptionalFeature ...)` (line 160) is true for a feature that exists but is disabled. **Inferred** (high confidence); same issue in the sibling scripts.
- **No integrity checks:** `adksetup.exe` is downloaded and run elevated, and the release zip and ISOs are used, without a hash or signature check. **Verified** (reading). Risk assessment is PaulBlart's call.
- **Slow downloads under 5.1:** `Invoke-WebRequest` with the progress bar on is very slow for multi-GB files in Windows PowerShell 5.1; set `$ProgressPreference = 'SilentlyContinue'` around the download. **Inferred** (well-known 5.1 behaviour).
- Lines 298 and 300 (`Remove-Item`, `Move-Item`) lack `-ErrorAction Stop`, so a failure there isn't caught by the surrounding `Try`. **Verified** (reading).
- Error messages are swapped: the outer `Catch` (download failure, line 279) says "Error attempting to install" and the inner one (install failure, line 274) says "Error attempting to download". **Verified** (reading).

## Developed expertise

- None yet beyond the observations above.

## Hypotheses to test

- The hard-coded ISO URLs (build 26100.1742) still resolve. **Hypothesis**: `Invoke-WebRequest -Method Head` on each, in M1.
- The next-step URL logged on success (`active-directory-lab-customize-the-windows-installer-isos`, line 120) differs from the Part II URLs in the README and may be dead. **Hypothesis**: check in M3.
