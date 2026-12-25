# OZO AD Lab Implement Customization Prerequisites: onboarding plan (variant 1)

Status: **Superseded** 2026-12-05. Never approved; replaced by the merge into `ozo-lab-implement-prerequisites` (PLAN.md).

> **Superseded (2026-12-05).** This draft was written for `ozo-ad-lab-implement-customization-prerequisites` and never approved. This repo was seeded from that one and now holds the merged `ozo-lab-implement-prerequisites` script (PLAN.md, "Merge into OZO Lab Implement Prerequisites"). Sections (a) and (b) were done through the phase 1 reviews, (c) is now M7, and (d) became the Pester suite in M6. The file was renamed to match the repo. The text below is kept as written, for history: it uses the old names and line numbers and is out of date.

Author: Pshelly, 2026-12-04.

## Context

`ozo-ad-lab-implement-customization-prerequisites.ps1` (v1.1.0, GPL-2.0, published to the PowerShell Gallery) is step 1 of the OZO AD Lab family:

1. **this repo** (Hyper-V, NAT switch, Windows ADK, OZO-AD-Lab release, Microsoft evaluation ISOs)
2. OZO-AD-Lab-Customize-ISOs (builds the two customised ISOs from what this step downloaded)
3. OZO-AD-Lab-Implement-Installation-Prerequisites
4. OZO-AD-Lab-Create-VMs
5. OZO-AD-Lab-Install-VMs (empty placeholder so far)

It downloads and runs an installer elevated, so it's the most security-relevant script in the family. It's published: keep parameters, defaults and behaviour; put new behaviour (for example hash verification that could refuse a download) behind opt-in switches unless the human agrees otherwise.

## (a) Read and understand

Order:

1. `../README.md`, `../CHANGELOG.md`.
2. The script (first read done 2026-12-04).
3. Write-up Part II: https://onezeroone.dev/active-directory-lab-part-ii-customization-prerequisites/
4. The OZO-AD-Lab repo's layout (`Builds/`, `ISO/`, `WIM/`, `Mount/`), since this script installs it to `C:\ozo-ad-lab` and OZO-AD-Lab-Customize-ISOs consumes it.
5. OZO module (`Get-OZOUserInteractive`, `Get-OZOYesNo`) and OZOLogger.
6. The ADK silent-install documentation (`adksetup.exe /quiet /features OptionId.DeploymentTools`) to learn its exit codes.

Questions to answer:

- The intended first-run, restart, re-run flow (see the re-run trap in `../KNOWLEDGE.md`).
- Do the hard-coded ISO URLs still resolve, and what happens when Microsoft retires them?
- Why does this script also create the NAT switch, when step 3 does too?
- Which PowerShell editions are supported?

## (b) Initial code review (Pshelly)

Scope: the script, its help and `PSScriptInfo`. Checks:

- `Invoke-ScriptAnalyzer -Path . -Recurse` (baseline 2026-12-04: 3 Information, nothing at Warning or Error). Manual review carries the weight because class bodies get little analysis.
- Bounded waits and exit codes for external processes (`adksetup.exe`).
- Download handling: integrity (hash, Authenticode), resumability, progress-bar slowness under 5.1, partial files left behind on failure.
- Destructive operations without `ShouldProcess`: deleting `%TEMP%\onezeroone-dev-OZO-AD-Lab*`, enabling a Windows feature, changing group membership, offering a restart.
- `-ErrorAction Stop` on every call inside `Try` (lines 298, 300 lack it); error message accuracy (download/install messages swapped).
- Idempotency and re-run behaviour.
- The duplicated methods shared with step 3; whether they belong in the OZO module.
- A test seam that doesn't change behaviour for Gallery users.

Early findings to confirm (details in `../KNOWLEDGE.md`):

- **Must fix:** unbounded wait loop for the ADK install (lines 269-271).
- **Must fix (likely):** re-run blocked after the Hyper-V restart (line 138).
- **Must fix (likely):** Hyper-V check tests presence, not `State` (line 160).
- **Should fix:** no integrity check before running `adksetup.exe` elevated (pending PaulBlart); swapped error messages; missing `-ErrorAction Stop`; no failure summary or exit code; slow `Invoke-WebRequest` on 5.1.
- **Consider:** `SupportsShouldProcess`; shared code in the OZO module; `Set-StrictMode`.

Output: one report grouped **must fix / should fix / consider**, each with `path:line`, why, and the fix as code. No code changes until the human approves.

## (c) Comments and documentation pass (Commela)

- House comment style; empty or stale comments ("Populate the ozoADLabISOs list" with no code under it; "Local variables" with none; "Determine if the user not is added").
- Comment-based help: `.SYNOPSIS` "See description."; add `.NOTES` on elevation, disk space and download size.
- README: `OZOADLabZipPath` default says `$Env:SystemDrive\ozo-ad-lab.zip` but the code uses `%USERPROFILE%\Downloads\ozo-ad-lab-latest.zip`; `OZOADLabISOs` is in the parameter table but missing from Usage; "he pattern" typo; `SimExePath` row missing its closing `|`.
- Link check: the next-step URL logged on success, and the Part II links.
- README credits section (the consultant and Pshelly, from `agents-documentation/README.md`).

## (d) Tests

**CRITICAL: there is no automated test suite.** Per the global testing standard this is a critical missing element.

Proposed Pester 5/6 suite in `tests/`:

- `tests/Unit/` runs on any workstation, unelevated, with no network and no system changes:
  - Mock `Invoke-WebRequest`, `Expand-Archive`, `Move-Item`, `Remove-Item`, `New-Item`, `Get-ChildItem`, `Test-Path`, the ADK launch (behind a wrapper so it can be mocked), `Start-Sleep`, `Get-WindowsOptionalFeature`, `Enable-WindowsOptionalFeature`, group and switch cmdlets, `Restart-Computer`, and the OZO and OZOLogger functions.
  - Cases: fresh host; Hyper-V present but disabled; restart pending, yes or no; ADK already installed; ADK install fails or never produces `oscdimg.exe` (must time out, not hang); GitHub API error; zip with no matching folder; ISO already present; ISO download fails; `C:\ozo-ad-lab` already exists; non-interactive session.
  - Assert the order of operations and that nothing destructive happens after a failed validation.
- `tests/Live/` (opt-in, tagged `Live`): `HEAD` requests to the three download URLs to catch link rot, run on demand only. A full run belongs on a disposable Windows VM, not the workstation; discuss with the human before building it.
- Run under 5.1 and 7 if both are claimed.
- Command to document once it exists: `Invoke-Pester -Path .\tests\Unit -Output Detailed`.

## Teammates

- **PaulBlart:** review the download-and-execute chain (unverified `adksetup.exe` run elevated, GitHub `releases/latest` zipball trusted as-is, ISOs without hash checks) and the `%TEMP%` cleanup pattern, before M2 fixes are designed.
- **Linny:** Hyper-V host setup and NAT, and whether ADK Deployment Tools alone are enough on current Windows builds.
- **Lawra:** the script downloads Microsoft evaluation media and the ADK on the user's behalf; check whether the README should point users to Microsoft's licence terms.
- **Contesta:** once M4's suite is meant to be complete.
