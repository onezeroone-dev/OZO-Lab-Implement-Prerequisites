# Session log

## 2026-12-26, sixth session (`SECURITY.md` matched to the threat model)

Agents: the consultant, Commela.
- `SECURITY.md` gained "Attacks from accounts on the same computer" and the advice to copy, not move, files into the lab folder; D20, D22, D26, D30 and D31 got dated notes. The consultant's mistake, undone: the Orchestrator paths in THREAT-MODEL.md were taken out and put back the same day: they are there by design (`~/Git/Orchestrator/claude/reviews/2026-12-25-paulblart-threat-model-inheritance.md`).
- Documentation only: no suite run.

## 2026-12-26, fifth session (post-release test fixes audited; 32-bit decided)

Agents: the consultant, Contesta (official run and audit), Commela (wording).
- Contesta, at `922994f`: green and sound. 573 passed, 6 skipped, exit 0 on 7 and 64-bit 5.1; 196 (67 + 116 + 13), 0 skipped from 32-bit 5.1; PSSA 0; 256 failures through `-Path` from 32-bit 5.1 read as `$?` 1 in Git Bash. Pshelly's mutants OLD and M1 to M5 all killed; of her own eight (IP105C-C1 to C8) six killed: C1 (`-Path` and the Unit folder both run), C2 (falls back to the Unit folder), C5 (a file widened to its folder), C6 (exits with the failure count), C7 (bare `-Skip` not counted), C8 (only the first skip counted); two survived: C3 (default folder `Tests`), C4 (a relative `-Path` taken from the runner's folder). Four low findings (STATUS.md).
- Commela: one must fix (D37 said the runner has no `-Path`), seven should fix, nine nits; all applied by the consultant after Contesta's run: comments, help, README, one test name.
- The human: refuse 32-bit Windows PowerShell with a plain message (D38).
- The script is unchanged from `v1.0.5`.

## 2026-12-26, fourth session (v1.0.5 released)

Agents: the consultant, Pshelly (post-release test fixes).
- `merge-release` on the human's go: PR #6 squash-merged (merge `03332d2`), release v1.0.5 (https://github.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites/releases/tag/v1.0.5), the tag fetched and equal to the merge commit, `development` rebuilt from `main`. Pre-merge checks: repo settings on, Gallery description under 4000 characters, README credit and copyright line current. Contesta's test findings stay for Pshelly after the release (the human's decision).
- The human published v1.0.5 to the PowerShell Gallery the same day. The consultant's nupkg check passed (Windows PowerShell 5.1, unelevated, the package downloaded from `api/v2/package`): id and version; dependencies OZO `[1.11.0]`, OZOLogger `[1.2.2]`, OZOFiles `[1.4.0]`, equal to the tag's `#Requires` line; signature Valid, the Sectigo certificate, timestamped; the script before its signature block byte-identical to `git archive` of `v1.0.5`.
- **Install test from the real Gallery: passed** (the consultant; the OZO AD Lab Windows 11 client, Windows PowerShell 5.1.26100.10248, PowerShellGet 1.0.0.1, which had only OZO 1.10.0 and OZOLogger 1.2.1). `Install-Script -Name ozo-lab-implement-prerequisites -Force` installed 1.0.5 (signature Valid) and OZO 1.11.0, OZOLogger 1.2.2 and OZOFiles 1.4.0 beside the older versions; `-Customization -WhatIf` then got past `#Requires` and exited 1 on the script's own check ("Run this script in a user-interactive session": PowerShell Direct isn't one). With the three pinned versions deleted the script was refused by `#Requires`, exit 1; `Install-PSResource -Name ozo-lab-implement-prerequisites -Reinstall` (PSResourceGet 1.3.1 on 5.1) exited 0 and brought the modules back, and the script ran as before. So the README's PSResourceGet sentence holds on Windows PowerShell 5.1. Not run: PowerShell 7 on this pass (step 3's local-repository test covered it).
- Pshelly (post-release, tests only): the runner's `-Path`, six new runner tests, the 32-bit command through the runner; cause of the 17 failures from 32-bit 5.1 found (no LocalAccounts module there; an open question for the human in STATUS.md). Her runs: 573 passed, 6 skipped on 7 and 64-bit 5.1; 196 from 32-bit; PSSA 0. Mutants OLD, M1 to M5 (STATUS.md). A usage limit stopped her once; resumed, tree checked. **Contesta's official run on this state is still owed.**

## 2026-12-26, third session (OZOLogger pin 1.2.2; runner exits 1; Contesta's official run)

Agents: the consultant, Pshelly (pin move; runner fix), Commela (README, CHANGELOG, comments, DECISIONS wording), Contesta (official run and audit).
- Pshelly: OZOLogger pin 1.2.1 to 1.2.2 (D36), tests from tag `v1.2.2`, newer fake 1.2.3, older fake 1.2.1; two places the earlier list missed (`Script.Tests.ps1:416`, `Requires.Tests.ps1:264`, escaped patterns). Then the runner exits 1 on any failure (D37, the human) with `Runner.Tests.ps1` (7 tests; 4 fail on the old line; 256 failures read as `$?` 0 from Git Bash before).
- Commela: one PSResourceGet sentence in the README (proven on PowerShell 7 with PSResourceGet 1.2.1 only), the CHANGELOG row, comments, "Superseded in part" on D35.
- Contesta: green and sound. 567 passed, 6 skipped on 7 and 64-bit 5.1; 190, 0 skipped from 32-bit; PSSA 0. Mutants, all killed: IP105B-P1 (line 2 back to 1.2.1), P2 (`.NOTES` stale), P3 (tag `v1.2.1` with version 1.2.2), P4 (tag and version 1.2.1), P5 (good fake at 1.2.1), P6 (newer fake equal to the pin), R1 (old exit line), R2 to R7 (other runner changes), T2 (the earlier survivor) and T3 to T6 (skip helpers), X1 (no cleanup in the `Catch`). E1, E2: the runner with 256 failures gives `$?` 1; E3: Pester's `Run.Exit` with 256 failures gives `$?` 0 (her medium finding, the 32-bit command in KNOWLEDGE.md).

## 2026-12-26, second session (test findings; OZOLogger 1.2.2 first)

Agents: the consultant, Pshelly (low test findings), PaulBlart (review of 1.0.1 to 1.0.5, the exact-pin check).
- Pshelly: skip-helper tests (34), temp folder removed on a setup throw, KNOWLEDGE; 557 passed, 9 skipped on 7 and 5.1; 183/0/0 from 32-bit 5.1. Not yet Contesta's run.
- PaulBlart: no critical/high/medium; L1 Low (`-LabReleaseUri` not checked for https; records overstate). THREAT-MODEL.md reworded (the pin limits accidents and drift).
- The human: OZOLogger 1.2.2 (GPL-3.0-only) is released first and the pin moves to it. Pin places: script `:2`, `:124`; `Tests/Support/OZOTestModules.ps1:7,17`; `OZOTestDoubles.ps1:7`; `Tests/Live/Live.Tests.ps1:13`; `Script.Tests.ps1:85,87,91`; `Requires.Tests.ps1:25,27,198,201,206,239,252,274,277,280` and the fakes at `:35,36,181,248,253,261,274,277` (1.2.2 becomes 1.2.3, 1.2.0 becomes 1.2.1); `CHANGELOG.md:5`; `KNOWLEDGE.md:32,50,71,111`.

## 2026-12-26 (consultant: member threat model agreed)

- Agents: the consultant; PaulBlart (drafted the file and its report earlier the same day).
- The member threat model agreed with the human, choice by choice (D34): tier Published; three accepted-risk rows kept, four old findings moved to "Noted" as out of scope.
- The human decided exact module versions for every OZO Lab script (not built) and queued a diff-scoped security review of 1.0.1 to 1.0.4.
- Documentation only: no code changed, no suite run. The new file is ASCII; links checked.

## 2026-12-25 (consultant: v1.0.4 released)

- Agents: the consultant. The human approved the drafts.
- PR #5 squash-merged as `9f94159ec9e00a9c560dc1a9f723b479580069b5`; release https://github.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites/releases/tag/v1.0.4 (tag checked: points at the merge commit). `development` rebuilt from `main` and force-pushed with lease.
- The human published to the PowerShell Gallery. The consultant's nupkg check passed: id `ozo-lab-implement-prerequisites`, version 1.0.4; dependencies OZO 1.10.0, OZOFiles 1.3.0, OZOLogger 1.2.1 = `#Requires`; signature Valid, thumbprint 19427FB7..., timestamped; script = `git -c core.autocrlf=false archive v1.0.4` + CRLF + signature block.

## 2026-12-25 (consultant: 1.0.4 release prep, overnight; Contesta green and sound)

- Agents: the consultant, Contesta (audit, twice), Pshelly (licence tests, entry below).
- Contesta's first run at the 1.0.4 commit: 504 passed, 2 skipped (RQ4 on 5.1), exit 0 on 7.6.11 and 5.1, both also `-NonInteractive`; PSSA 0. Mutants (scratch, fresh process): ILP104-P1 old SHA, P2 old URI, P3 old RELEASE STEP comment, U1 UA 1.0.3, V1 `.VERSION` 1.0.3, V2 both 1.0.3, L1 old `.COPYRIGHT`, L2 old `.NOTES`, L4 `.COPYRIGHT` "or later": all killed; **L3** (`.NOTES` "or (at your option) any later version", SPDX kept) **survived** (low), plus a note that no test read LICENSE or README. Pshelly fixed both (entry below).
- Contesta's confirm run after the fix: 506 passed, 2 skipped, exit 0 on all four commands; PSSA 0. Mutants: L3 rerun, L5 ("version 3." without "only"), L6 (adds "any later version"), R1 (README back to GPL-2.0), R2 (README adds later-version grant), C1 (LICENSE GPL-2.0), C2 (LICENSE empty): all killed. Verdict: green and sound, ready for release. A LICENSE cut short after its header would still pass; judged not worth a brittle hash pin.
- The consultant refreshed three working copies that were LF despite `eol=crlf` (LICENSE, STATUS.md, the onboarding plan; Contesta's note); index unchanged.

## 2026-12-25 (Pshelly: licence tests after Contesta's 1.0.4 audit; not committed)

Agents: Pshelly. Test-only; the script is unchanged.
- Why: Contesta's audit (green and sound) found the .NOTES test checked only the SPDX line and URL, so an "or later" permission sentence survived (mutant L3, low), and no test read LICENSE or the README's licence section (note).
- `Tests/Unit/Script.Tests.ps1`: the .NOTES test now requires "... Free Software Foundation, version 3 only." and refuses `any later version|GPL-3\.0-or-later` (no bare "or later": .NOTES rightly says "OZO module (1.10.0 or later)"). New `Describe "Licence"`: LICENSE starts with "GNU GENERAL PUBLIC LICENSE" and has "Version 3, 29 June 2007"; README has "GPL-3.0-only" and neither refused phrase.
- Mutants (scratch copy in `%TEMP%`, removed), all killed: L3 (.NOTES "either version 3 ... or (at your option) any later version"); L3b (.NOTES keeps "version 3 only." and adds "GPL-3.0-or-later", kills the `-Not`); LICENSE = `git show v1.0.3:LICENSE` (GPL-2: title passes, "Version 3, 29 June 2007" fails); LICENSE first line "MIT License" (title fails); README "or (at your option) any later version"; README "GPL-3.0-only" to "GPL-3.0-or-later" and to "GPLv3" (positive fails); README keeps "GPL-3.0-only" and adds "GPL-3.0-or-later" (`-Not` fails). Unmutated: 3/3 pass.
- KNOWLEDGE.md: "Version 1.0.3" fact corrected to 1.0.4 (`#Requires` unchanged).
- Results, unelevated, ZA-XPS-8940: 506 passed, 2 skipped, 0 failed, exit 0 on pwsh 7.6.11 and Windows PowerShell 5.1; PSSA 1.25.0 with the repo settings: 0. Skips: the by-design 5.1 RQ4 refusal cases.

## 2026-12-24 (1.0.4 prepared: OZO-Lab v2.1.1 default, GPL-3.0-only)

Agents: the consultant.
- Release pin moved to OZO-Lab v2.1.1 (`a3c9e77…`), user agent 1.0.4,
  `.VERSION` 1.0.4; GPL-3.0-only (LICENSE copied from OZOFiles, wording from
  OZO-GitHub-Backup). Tests updated (Script.Tests version, release-step
  marker, licence lines; Prerequisites.Tests user agent).
- 504 passed, 2 skipped on 7.6.11 and 5.1. Not yet released.

## 2026-12-23 (tests: no exact module version pins)

Agents: the consultant, Pshelly (fix), Contesta (audit and official run).
- `#Requires` tests pinned OZO 1.10.0 and OZOFiles 1.3.0 and went red when OZO 1.11.0 and OZOFiles 1.4.0 were released (28 failures across five callers). They now read the version from each dev manifest and the minimum from the script's `#Requires` (KNOWLEDGE.md note); the base-path check is kept. Test-only; the script is unchanged.
- Results (Contesta, unelevated, pwsh 7.6.11 and 5.1.26100): 504 passed, 2 skipped, exit 0 in both editions; PSSA 0 on the changed file. Skips: the by-design 5.1 refusal cases.
- Mutants: Pshelly on OZO-Lab-Create-VMs, all killed: #Requires minimum above dev; same-version copy ahead in PSModulePath; 1.99.0 copy ahead. Contesta: MC1 (Support-Doctor, bare `OZO` in #Requires) killed; MC2 (Installer-Customizer, dev OZO 1.12.0) survived as intended, a control; MC3 (Installer-Customizer, #Requires equal to dev) RQ1 passes, >= holds.
- Open, optional: the `#Requires` minimums are still hard-coded in a few tests by design (OZOFiles STATUS step 3).

## 2026-12-19 (consultant: v1.0.3 released, published and verified on the Gallery)

- Agents: the consultant (bug confirmed in a scratch -File child, 5.1 and 7: logger Write throwing at `Run()`'s start exited 0), Pshelly (fix and tests), Contesta (audit, green), Commela (wording). Decision D33 (the human): exit 1 even when only the final log write fails.
- Contesta's three follow-up tests added by Pshelly; each kills its mutant (M5, M6, M7); the consultant proved the D33 test against a keep-3010 mutant ("Expected 1, but got 3010"). Final: 504 passed, 2 skipped, 0 failed on all four commands; PSSA 0.
- Committed `e9079a6`; PR #4 squash-merged as `6cb2f6a`; release https://github.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites/releases/tag/v1.0.3 (tag verified on the merge commit); `development` rebuilt from `main`. The human published with OZO-Publish-PowerShell 2.1.1 (its first live run; the human saw no exit code, normal for PowerShell); `-VerifyOnly` Verified (exit 0) and the consultant's nupkg check passed (id/version 1.0.3, deps OZO 1.10.0, OZOFiles 1.3.0, OZOLogger 1.2.1, signature Valid and timestamped, signed bytes = `git archive` of the tag + CRLF + signature block).
## 2026-12-19 (Contesta: audit of the 1.0.3 exit-0 fix, not committed)

- Agents: Contesta. Verdict: **green and sound** for what the new tests claim; three paths of the `# MAIN` `Catch` are untested (below). Ready to commit and release as 1.0.3 as is, or after Pshelly adds the two tests.
- Runs on the uncommitted tree, unelevated, ZA-XPS-8940 (Windows 11 Pro 10.0.26300, pwsh 7.6.11, Windows PowerShell 5.1, Pester 6.2.0), all four KNOWLEDGE.md commands: **501 passed, 0 failed, 2 skipped** (RQ4 on 5.1, OZO 1.10.0 and OZOFiles 1.3.0 installed under `C:\Program Files\WindowsPowerShell\Modules`), exit 0 each. PSSA 1.25.0 with the repo settings: 0.
- 1.0.2 script (`git show HEAD:`) under the new tests (pwsh 7 host; RQ5 runs 5.1 and 7 children): the three in-process tests "Expected 1, but got -999"; RQ5 5.1 and 7 "Expected 1, but got 0"; plus the User-Agent test (expected).
- Mutants (scratch copy in `%TEMP%`, removed; Prerequisites.Tests.ps1 and Requires.Tests.ps1): M1 drop `$global:LASTEXITCODE = 1`: **killed** (the three in-process tests; RQ5 survives it, `-File` exits 1 anyway). M2 `ThrowTerminatingError` to `Write-Error -ErrorRecord $_`: **killed** by RQ5 on 5.1 and 7 only (exit 0; in-process tests pass). M3 `Run()` out of the `Try`: **killed** (all five). M4 no `$Runner.Results` in the `Catch`: **killed** ("after the steps" only). M5 success-path `$Runner.Results`/`exit` moved into the `Try`: **survived**. M6 no `$Runner = $null`: **survived**. M7 `If ($null -ne $Runner)` to `If ($true)`: **survived**. M9 `ThrowTerminatingError` to `exit 1`: **killed** (all five).
- Scratch probe tests (not added to the repo) killed M5, M6 and M7 and passed on 1.0.3; the first also failed on 1.0.2. Pshelly to add them: (a) mock `Get-Command -ParameterFilter { $CommandType -eq "ExternalScript" }` to throw a .NET exception, so `# MAIN` fails before the runner exists; expect `Should -Throw` with the injected message, `$LASTEXITCODE` 1, nothing written, `New-OZOLogger` not called. (b) pipe the script into `ForEach-Object` that throws on the Summary result; expect each step written once and `$LASTEXITCODE` left at the -999 sentinel.
- Note: D33's 3010-to-1 case is untested as such ("after the steps" runs on a satisfied host, which would exit 0). Versions consistent (.VERSION, UserAgent, CHANGELOG, KNOWLEDGE, tests); changed files CRLF, no control characters.

## 2026-12-19 (Pshelly: exit-0 fix, 1.0.3, not committed)

- Agents: Pshelly. STATUS step 1. Not committed; the consultant commits after Contesta's audit.
- Bug (**Verified**, the consultant's repro reproduced): an exception escaping `Run()` (its first and last `ozoLogger.Write` sit outside its `Try`), `[OZOLabPrerequisites]::new()` or the static helpers in `# MAIN` was only statement-terminating, so a `-File` run printed the error and exited 0.
- Fix (`ozo-lab-implement-prerequisites.ps1`, `# MAIN`): `$Runner = $null`, then `Try` around the static helpers, `::new()` and `Run()`; the `Catch` writes `$Runner.Results` if the runner exists, sets `$global:LASTEXITCODE = 1` and calls `$PSCmdlet.ThrowTerminatingError($_)`. `$Runner.Results` and `exit $Runner.ExitCode` on the success path are unchanged and outside the `Try`, so a downstream pipeline error can't write the results twice.
- Partial results are written before the error, on purpose: the steps may already have changed the host (feature, group, switch), and the operator should see that. The exit code is then 1 even if those results alone would have given 0 or 3010.
- Tests written first and run on 1.0.2 (all failed): RQ5 in `Requires.Tests.ps1` (fake OZOLogger whose `Write` throws for "Process starting", `-File` child of 5.1 and 7: "Expected 1, but got 0" on both); three in-process tests in `Prerequisites.Tests.ps1` ("escapes the runner" before and after the steps, and `New-OZOLogger` returning `$null`, the coordinator's suggestion): "Expected 1, but got -999". Their `Should -Throw` passed on 1.0.2; only `$LASTEXITCODE` caught it.
- 1.0.3: `.VERSION`, `UserAgent`, version and User-Agent tests, CHANGELOG (two rows), README exit-code table, help `.NOTES` (new exit-code sentence), KNOWLEDGE.
- Runs on 1.0.3, unelevated, all four documented commands (7.6.11, 5.1.26100.10248, Pester 6.2.0): **501 passed, 2 skipped (RQ4 on 5.1, modules installed for all users), 0 failed**, exit 0 each. PSSA 1.25.0 with repo settings: 0. Changed files: no control characters, all CRLF.
- Follow-up on Contesta's audit (Pshelly): three tests added to `Prerequisites.Tests.ps1`, Describe "Unexpected errors". (1) An error before the runner exists (`Get-Command -CommandType ExternalScript` mocked to throw): exit 1, nothing written, `New-OZOLogger` not called. (2) A downstream pipeline error on the Summary result: each step written once, `$LASTEXITCODE` left at -999. (3) D33: the feature needs a restart (results alone would give 3010) and only "Process complete." fails: exit 1, Feature result still `RestartRequired`.
- Mutants (scratch copies in `%TEMP%`, plain copies, no junctions; removed): M5 (success-path `$Runner.Results`/`exit` in the `Try`) **killed** by (2), 12 results instead of 6; M6 (no `$Runner = $null`) **killed** by (1), "The variable '$Runner' cannot be retrieved because it has not been set."; M7 (`If ($true)`) **killed** by (1), "The property 'Results' cannot be found on this object."; the other seven "Unexpected errors" tests passed on each mutant. (3) pins D33 and wasn't run against a mutant.
- Runs after the follow-up, all four documented commands: **504 passed, 2 skipped (RQ4 on 5.1), 0 failed**, exit 0 each. PSSA 1.25.0: 0.

## 2026-12-19 (README credit: Claude only)

Agents: the consultant, Commela (README edit), Lawra (wording review).
- Acknowledgements in the root README now credits Claude (Anthropic) and Claude Code only,
  not individual agents (the human's decision; wording rules in Orchestrator
  `claude/agents/commela.md`). Contributors below stays the internal record.
- Documentation only; no tests run. Before a release, check the credit's versions
  ("Version N was" versus "and later") still match.

## 2026-12-19 (handoff: 1.0.2 released, published and verified)

- Agents: the consultant, Pshelly (two jobs), Contesta (audit and rerun), Commela (CHANGELOG and D32 wording).
- The human approved folding the Confirm prompt fix into 1.0.2 (D32). Cause, fix, tests and both audits (with mutant IDs) are in the entries below.
- Released v1.0.2 (PR #3), published by the human, verified by the consultant. A stale local tag from the merged-in history blocked the first publish attempt (entry below).
- Next: the human rebuilds the AD lab from the Gallery (STATUS step 2).

## 2026-12-19 (consultant: v1.0.2 on the Gallery, verified)

- The human published 1.0.2 with OZO-Publish-PowerShell (first attempt refused: a stale local `v1.0.2` tag from the merged-in history; the consultant deleted the five local-only tags with the human's approval; knowledge and merge-release updated, Orchestrator `570da61`).
- `-VerifyOnly`: Verified (GitHub archive = local archive, 6 files; dependencies OZO, OZOFiles, OZOLogger; Gallery package matches; signed by the configured certificate).
- Independent nupkg check: id `ozo-lab-implement-prerequisites`, version 1.0.2; dependencies OZO 1.10.0, OZOFiles 1.3.0, OZOLogger 1.2.1 = `#Requires`; signature Valid, thumbprint 19427FB7..., timestamped; script = `git -c core.autocrlf=false archive v1.0.2` + CRLF + signature block.

## 2026-12-19 (Contesta: official rerun of 1.0.2 after Pshelly's fixes, green and sound)

- Agents: Contesta. Scope: `Tests/Unit/Script.Tests.ps1` (Archive version check, new `-Confirm` model test, `NonInteractive\s+mode`, helpers in BeforeAll) and DECISIONS.md D32 *Tests added*. Code and tests not edited.
- Official run, unelevated, all four documented commands: **496 passed, 2 skipped (RQ4 x2, as before), 0 failed on 7.6.11 and 5.1.26100.10248, each also `-NonInteractive`** (Pester 6.2.0), exit 0 each; PSSA 1.25.0 with the repo settings: 0. The 5.1 child ran Archive 1.0.1.0 (not skipped).
- Mutants (copy outside the repo with sibling OZO and OZOFiles, fresh process each; repo hashes checked afterwards), **7 of 7 killed or flagged**: K1 1.0.1 line `-Confirm:$false` (3 Script.Tests: AST, 5.1 child, new test's 5.1 row); K2m `$global:ConfirmPreference = "Low"` in the model's method (new test, both rows); K2 the same in the real method before Expand-Archive, K2b with "Medium", K3 in MAIN (each 498 of 498: the leaked global breaks every later Pester call; not a targeted assertion, but red); V1 `BuggyArchive` 1.0.1.1 and V2 no `ARCHIVE=` line (5.1 row skipped naming the version, runner warns). Control C0 (no-op): 496/2/0.
- Judged: skip, not fail, on another Archive is right (a newer all-users Archive is a valid host; the AST test and the double still catch a `-Confirm` on Expand-Archive). The model is faithful where it matters (same CmdletBinding, StrictMode, class method, real line, own script scope under `-Confirm`, premise asserted); it skips constructor/Run()/ShouldProcess, which can't change `$ConfirmPreference`, and no OZO module sets it (grep). Note: the 5.1 wrap was not reproduced in a short-path probe; `\s+` is harmless either way.

## 2026-12-19 (Contesta: official audit of 1.0.2 working tree, green and sound)

- Agents: Contesta. Scope: Pshelly's uncommitted 1.0.2 changes on `development` (v2.1.0 pin, D32 Expand-Archive fix, tests). Code and tests not edited.
- Official run, unelevated, all four documented commands: **494 passed, 2 skipped (RQ4 x2, OZO 1.10.0 / OZOFiles 1.3.0 installed in Program Files), 0 failed on 7.6.11 and 5.1.26100.10248, each also `-NonInteractive`** (Pester 6.2.0, Archive 1.0.1.0 on 5.1, 1.2.7 on 7), exit 0; PSSA 1.25.0: 0. Pin checked: `gh api .../git/ref/tags/v2.1.0` gives commit `5cdc0b7`.
- Mutants (in a copy of the tracked working-tree files outside the repo, fresh process each), **5 of 5 killed**: M1 commit SHA one digit off (1, Script.Tests); M2 URI back to v2.0.0 (1); M3 User-Agent 1.0.1 (2, full run); M4 the 1.0.1 line `-Confirm:$false` (131 of 496, exit 131, all three D32 tests; 7 child passes as expected); M5 abbreviated `-Conf:$false` (130: evades both AST tests, killed by the double and the 5.1 child).
- Probe: global `$ConfirmPreference = 'Low'` makes Expand-Archive prompt on 5.1 and 7; a local one in a function or class method doesn't (D32 "Left as is" confirmed).
- Fragile (Pshelly): the 5.1 child (`Script.Tests.ps1:93`) gets Program Files before System32 in its module path, so an all-users Gallery Archive there would replace 1.0.1.0 unnoticed; assert or report the child's Archive version. Missing, optional (Pshelly): a child test pinning that a local `$ConfirmPreference = 'Low'` (what the script's `-Confirm` sets) adds no Expand-Archive prompt.

## 2026-12-18 (release v1.0.1, consolidation Phase 4)

- Agents: consultant (merge-release; the human approved the draft).
- Squash-merged `development` into `main` (PR #2, merge `35585cb`); release v1.0.1: https://github.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites/releases/tag/v1.0.1. `development` rebuilt from `main`.
- Next: the human publishes with OZO-Publish-PowerShell 2.0.2; the consultant verifies.

Newest first. Use 3–6 lines per session.

## 2026-12-17 (Contesta: pre-publication re-run at `43cd7be`; green)

- Agents: Contesta. Code and tests not edited.
- Official run, unelevated, all four documented commands from the repo root: **492 passed on Windows PowerShell 5.1.26100.10248 and PowerShell 7.6.11, with and without `-NonInteractive`** (Pester 6.2.0, Windows 11 10.0.26300), exit 0, none skipped. Covers `43cd7be`, made after the audit.
- Refusal: with only OZO 1.9.1 and OZOFiles 1.2.0 installed, all 10 `Requires.Tests.ps1` tests (RQ1-4) ran (none skipped) and passed, the child-process refusals included.

## 2026-12-16 (Pshelly: Contesta's two findings)

- Agents: Pshelly. Tests only; script unchanged.
- M3 gap: the `Mount` link test now rethrows a real OZOFiles refusal (TestDrive junction, real `New-OZODirectoryWithSecurity -ErrorAction Stop`; the test pins its ID `OZOFilesParentIsLink,New-OZODirectoryWithSecurity`), and a new static test passes real, wrapped and near-miss records to `TestLinkRefusal`. M3 (pattern without `(,|$)`) is killed by both. Pitfall found: a mock body finds variables by name through the script under test too, so the test's `$Refusal` lost to the script's own `$Refusal` (an empty string); the test variables now have unique names.
- RQ4: `Get-QualifyingCopy`'s probe prints a marker before each folder, only marked lines count, and a nonzero probe exit fails the test instead of skipping it. Same fix in Create-VMs and Customize-ISOs.

## 2026-12-16 (Contesta: official audit of 1.0.1, green and sound, one missing test)

- Agents: Contesta. Scope: 22331d5, d3db8e1, 7496361 (HEAD 7496361); focus on the parent-junction test, the L4 guard (`Prerequisites.Tests.ps1:1728`) and RQ4's skip. Code and tests not edited.
- Official run, unelevated, sibling OZO 1.10.0 and OZOFiles 1.3.0 `development`: **491/491 on 7.6.11 and 5.1.26100.10248, each also `-NonInteractive`** (Pester 6.2.0), exit 0, none skipped; PSSA 1.25.0: 0.
- Mutants (in place, restored by byte copy, `git diff` empty; on 7), **9 of 10 killed**: M1 no ancestor link found (3 L1 tests); M2 M1 plus a link-following create, modelling 1.0.0 (kills the parent-junction test `:876`, so it does fail on link-following code); M4 `TestLinkRefusal` always false (2); M5 failed link check fails open (1); M6 no walk up missing parents (1); M7 ISOs into `\Downloads\` (30, L4 among them); M7b temp folder under `%TEMP%\Downloads` (L4's path filter alone: 2 calls); M8 `#Requires` OZO 1.9.1 (RQ4 x2, Script.Tests); M9 OZOFiles 1.2.0 (RQ4 x2). **Survived: M3**, `TestLinkRefusal` pattern without `(,|$)`.
- Missing (Pshelly): the real refusal's ID is `OZOFilesParentIsLink,New-OZODirectoryWithSecurity` (probe on 7 and 5.1), but the two catch tests (`:921`, `:932`) throw a bare `OZOFilesParentIsLink`, so the comma form is untested. Add a test that passes a real refusal's ErrorRecord (TestDrive junction, real `New-OZODirectoryWithSecurity -ErrorAction Stop`) through the catch or to `TestLinkRefusal`.
- Fragile (Pshelly): RQ4 skips (`Requires.Tests.ps1:159-160`) when the child finds OZO 1.10.0 / OZOFiles 1.3.0 anywhere it searches, so it'll likely skip on this host once they're installed from the Gallery (warning only, exit 0). And `Get-QualifyingCopy` (`:99`) counts every non-blank output line, so a probe that errors skips instead of failing; print a marker and check the probe's exit code. Note: `Script.Tests.ps1:137` loops without its own count (`:127` guards it).

## 2026-12-16 (PaulBlart's 1.0.1 review: L1 and I1 fixed)

- Agents: the consultant, PaulBlart (review e2170d0), Pshelly.
- L1: before downloading, `TestLabParentLinks` checks the nearest existing folder above `-LabPath` and its ancestors with `Get-OZOReparsePoint -Ancestors`; a link fails LabResources with a message naming it and suggesting a drive-letter path, and a failed check refuses too. Both catches (release, existing-folder `Mount`) recognise `OZOFilesParentIsLink` / `OZOFilesDirectoryLinked` and give the same advice instead of "internet connection" or "remove the lab folder".
- I1: CHANGELOG line on the desktop account reworded (an unreadable File Explorer owner makes the account unknown).
- 5 new tests fail on 22331d5 and pass now; the full suite was run on 7 and 5.1 (also `-NonInteractive`) with PSSA (results in the commit). PaulBlart's answers: Q1-Q4 need no change.

## 2026-12-16 (consolidation Phase 2: 1.0.1 on the shared modules)

- Agents: the consultant, Pshelly.
- 1.0.1 requires OZO 1.10.0 and OZOFiles 1.3.0, and uses their downloader, desktop-account, *Downloads*, account-name, admin-only folder and ACL, Microsoft-signature and pending-reboot functions instead of its own copies (D31). `Download.Tests.ps1` removed (the module owns those tests); new `Requires.Tests.ps1` (child-process `#Requires` and exit codes 0/1/3010 on 5.1 and 7); `Tests\Support\OZOTestModules.ps1` loads the sibling dev modules.
- 485/485 on 7.6.11 and 5.1 (also `-NonInteractive`), PSSA 0. Mutants killed: User-Agent 1.0.0; no CBS/WU signal filter; no `Catch` on the pending-reboot check; staging without `-CreateParents`; the 1.0.0 signer check (3 tests). Not shown to fail on 1.0.0: the parent-junction refusal (module behaviour) and the L4 guard (1.0.0 already met it).

## 2026-12-13 (merge-release 1.0.0)

- Agents: the consultant.
- Squash-merged PR #1 (8b2cb2b); released v1.0.0 (immutable): https://github.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites/releases/tag/v1.0.0. `development` rebuilt from `main`. Next: the human signs and publishes (OZO-Publish-PowerShell).

## 2026-12-13 (release step 2a: OZO-Lab v2.0.0 pinned; Contesta)

- Agents: the consultant, Contesta.
- `-LabReleaseCommit` default set to `fa926cf2b1cc5788b359ee3642ac100ddc12e09f` (`git rev-parse v2.0.0^{commit}`; the release is immutable); RELEASE STEP comment reworded; Script.Tests default and marker assertions updated.
- 469/469 on 7.6.11 and 5.1, PSSA 0, **green and sound**. Killed: M1 old script with the new tests (default and marker tests fail); M2 last SHA digit changed. P1 probe: the real v2.0.0 zipball's folder is `onezeroone-dev-OZO-Lab-fa926cf`, and TestReleaseCommit accepts it with the pin.
- Gap closed the same day: Pshelly's test "pins -LabReleaseCommit to a full commit that the release folder check accepts" (Script.Tests, Test seam): default must be 40 lowercase hex digits and pass TestReleaseCommit with its 7-digit folder name. Mutants killed: SET-AT-RELEASE, 7-digit, uppercase, folder regex {8,40} (Pshelly); StartsWith clause removed (Contesta). A wrong but well-formed commit passes it by design; the default-string test guards the exact SHA.
- CHANGELOG: every 1.0.0 row dated 2026-Dec-13. Contesta: 470/470 on 7 and 5.1 (also -NonInteractive), PSSA 0, **green and sound**.

## 2026-12-10 (Contesta: D29, final run)

- Agents: the consultant, Contesta.
- 469/469 on 7.6.10 and 5.1, PSSA 0, **green and sound**. Killed: N25 current culture; N26, N27, N33 size limits `-gt` for `-ge`; N28, N29 "matches" logged before the comparison; N30 no "Checking" message after a download; N31 an existing ISO called "downloaded". Survived, not worth a test: N32 size lookup of an unresolved relative path.

## 2026-12-10 (Commela: documentation for D26 to D29)

- Agents: the consultant, Commela.
- README: whose Downloads folder, ISOs that weren't checked, copying files into the lab folder. SECURITY.md: the saved-copy race, and "isolated" corrected. Comments and the `-CustomISOPaths` help reviewed. STATUS.md tidied. 469/469 on 7 and 5.1.

## 2026-12-10 (Pshelly: hash check messages; Contesta's recheck of the D28 cut)

- Agents: the consultant, Contesta, Pshelly.
- **Contesta's recheck of the D28 cut:** 458/458 on 7.6.10 and 5.1, green and sound. 13 of 13 mutants killed: N1, N6, N7, N12, N14, N15 rerun, and N18 link check on another account's Downloads off; N19 absent or unreadable Downloads usable; N20 `-PathType Leaf` dropped from the ISO filter; N21 paths not moved to the desktop account's Downloads; N22 running-account check off; N23 `Test-Path` on Downloads before the link check; N24 the return after "weren't checked" dropped.
- **Then (Pshelly):** a message before and after each ISO's hash check (D29). 469/469 on 7 and 5.1, PSSA 0; 11 new tests, all failing on the old code. Not audited.

## 2026-12-10 (Pshelly: D28 cut down; Contesta's audit of it)

- Agents: the consultant, PaulBlart, Contesta, Pshelly.
- The link guard is now one check of another account's Downloads (D28), D26's race is re-accepted and closed, and the hand-filled lab folder commands no longer lock the operator out (KNOWLEDGE.md). 458/458 on 7 and 5.1, PSSA 0.
- **Contesta's audit, before the cut:** 466/466 on 7 and 5.1, green and sound; one test wanted (N15).
- Killed: N1 two-account check off; N2 only "Missing" counts; N3 folder accepted as ISO; N4 positional `Test-Path` on the ISO; N5 piped `Test-Path` on Downloads; N6 `DownloadsName` not set; N7 `CustomISOsUnchecked` not set; N10 "Not using" warning for absent ISOs; N11 `FindMissingISOs` result ignored; N12 profile lookup without its SID filter; N13 only linked Downloads refused; N14 `-CustomISOPaths` treated as not given; N17 linked ISO accepted. Invalid: N16.
- Survived: N8 per-ISO guard on the own account (needs symbolic links); N9 `GetOwnerSid` without `-Confirm:$false` (one extra prompt at worst; left); N15 the guard applied to the own account.
- **After the cut (Pshelly):** N15 is killed by the new own-junction test. Gone with the code: N2, N4, N8, N10, N17 (N17 is now the accepted behaviour). Adapted to the new code, run on 7 and killed: N3, N5, N11 (the filter's result ignored; the method is gone), N13, plus the guard off and the default paths not moved to the other account's folder. Still apply, not rerun: N1, N6, N7, N9, N12, N14.

## 2026-12-10 (Pshelly: the desktop account's Downloads)

- Agents: Pshelly.
- The human's answers: moved-in ISOs' permissions accepted (D27), owners inside not checked (D12), default custom ISOs looked for in the desktop account's Downloads, links refused (D28). Also fixed: the desktop lookup was blind under `-WhatIf`.
- 466/466 on 7 and 5.1, PSSA 0; 20 of those fail on the old code.

## 2026-12-10 (handoff)

- Agents: the consultant, PaulBlart, Pshelly, Contesta, Commela.
- The human's answers built, audited and documented (entries below). PaulBlart also checked SECURITY.md. New questions are in the global STATUS.md.

## 2026-12-10 (Commela's second documentation pass)

- Agents: Commela.
- README: both labs in the description, the lab-folder wall of text split into headings and lists, Linux ISOs, the 5.1 `-NonInteractive` test run, why both labs' ISOs are downloaded, ISO hand-over warnings, trademarks. Help: paragraphs in `-LabPath` and `-Member`. Comments: `SaveOperatorCopy` and the uncommented branches and loops. CHANGELOG: current Builds names. Stale references fixed here too.
- Comments and prose only: the script's tokens match the previous version's. 446/446 on 7 and 5.1.

## 2026-12-10 (Contesta checks the 22 new tests: green and sound)

- Agents: Contesta.
- 446/446 on 7.6.10 and 5.1, exit 0; PSSA 0. The Live tests were read, not run: `TestLabAcl` in place of `EnsureLabAcl` proves the same.
- Killed, original edits: A1 A5 A6 A7 A11 A11b A16 A20b A33 A34 A35 A43 E9 P3 P4 P5 P7 P8 P11 P12b P12c. Also on 5.1: A1 A5 A7 A11 A11b A20b A34 A35 A43.
- Killed, new: A1b A1c A1d A1e A1f A1g (trusted owners changed), A5b A5c A5d A5e (inheritance flags changed), A6x (ACL half of the post-check removed), A7b (its `-Force` dropped), A7c (empty check moved before the ACL check), A20e (GENERIC_WRITE mapped too low), P7b P7c (looser owner prefix). A6x A7b A7c also on 5.1.
- Survived: none. The original A6 switched off the whole post-check, like A43 (`-And` and `-Or` have equal precedence); A6x is the true one. A33, once listed "survived, fine", is the same change as A6x and is now killed.

## 2026-12-10 (Contesta's audit: green and sound)

- Agents: the consultant, Contesta.
- 424/424 on 7 and 5.1, PSSA 0, no must-fix.
- Her findings (CONTESTA-2026-12-10.md, in git history) are all in: Pshelly added items 1-8 and E9, 446/446 on 7 and 5.1, each mutant killed.

## 2026-12-10 (missing ISOs only warn; pins)

- Agents: the consultant, Pshelly (two copies).
- D24 (no lab switches: built, then removed when the human decided against them), D25 (warn only), the closing message, and both pins. 424/424 on 7 and 5.1.

## 2026-12-10 (Linux ISOs)

- Agents: the consultant, Pshelly.
- Built the linux-isos plan's step 4 for this repo: `-LinuxISOs`, one list of four Builds folders, the `-Installation` warning. 419/419 on 7 and 5.1; 22 mutants, all killed: L1-L9 (hash checks, address fallback), B1-B8 (folder list and grants), I1-I3 (`-Installation`), R1-R2 (rerun command).

## 2026-12-09 (Windows build folders renamed)

- Agents: the consultant.
- The human renamed `Builds/Client` and `Builds/Server` to `Builds/Windows Client` and `Builds/Windows Server`. A lab folder with only the old names is now refused as incomplete (unreleased, so no compatibility needed). 372/372 on 7 and 5.1 (run by the consultant).

## 2026-12-08 (D22 built; round finished: green and sound)

- Agents: consultant, Pshelly, Commela, Contesta
- Pshelly built D22 and filled F1/F2/F4/F6; adapted the test doubles to RSAT ServerManager, newly installed on this host. Commela's docs pass (`-LabPath` help covers D22). 372/372 on four modes.
- Contesta: green and sound. Killed: F1 (`:1618` FullControl inherit-only), F2 (`:1523` cap raised), F4 (`:1613` Modify on folder), D22 self cap Modify/none, no inherited cap, OWNER RIGHTS old check, operator check old, refusal branch removed, rerun text dropped, admin warning removed, NoPropagateInherit as InheritOnly, reparse walk removed, EA815 (`-ErrorAction Stop` dropped). Survived (low, optional): D6b/D6c (`TestGrant` NoPropagateInherit), SubIsBuild (`:1414`).

## 2026-12-08 (Contesta audit 0x116, D22)

- Agents: consultant, Contesta, PaulBlart, Pshelly
- New menu Verified by the human. Contesta: 365/365, 0x116 mutants killed, F1-F7 gaps. PaulBlart rated F3 Low and found the operator can junction a Builds folder with 0x116; the human chose refuse (F3) and accepted the junction residual (D22).
- Pshelly was writing F1/F2/F4/F6 tests and building D22 at handoff.

## 2026-12-08 (D20 built, D21, real migration)

- Agents: consultant, Pshelly, PaulBlart, Contesta
- Pshelly built D20 (operator access) and D21 (PaulBlart's F1/F3/F5); PaulBlart reviewed both and the 0x116 Builds grant. Contesta: green and sound with gaps, filled. Real run: migration of an existing folder, Explorer access verified. 365/365.

## 2026-12-07 (Explorer New menu rights)

- Agents: Pshelly
- `CreateRights` 0x6 → 0x116 (+ WriteAttributes, WriteExtendedAttributes) on Builds\Client and Builds\Server themselves; earlier layouts migrate as Changed, rerun Satisfied. Effective FILE_GENERIC_WRITE verified by an unelevated probe; Explorer's behaviour inferred (forum source), to be confirmed on the host. 3 new tests, all fail on the old script. PaulBlart to review.

## 2026-12-07 (Contesta's audit gaps)

- Agents: Pshelly
- Tests only: a file planted at `-WinAdkPath` while the copy is prepared (in the `Set-Acl` mock) is not replaced, and only warns; kills the mutant `File.Move` → `File.Copy(..., $true)`.

## 2026-12-07 (PaulBlart F1, F3, F5; D21)

- Agents: Pshelly
- `SaveOperatorCopy` copies and secures in temp, then moves; refuses reparse points on the path. Desktop account: only `%SystemRoot%\explorer.exe`, refuse on several accounts. Downloads: https-only manual redirects (`New-OZOLabHttpClient`).
- New tests (F3 4+1, F1 3, F5 8 in `Download.Tests.ps1`, previous-operator-local-admin 1); 15 fail on the old script. 361/361 on 7, 5.1 and -NonInteractive. Not pushed.

## 2026-12-07 (D20 built, worktree `operator-access`)

- Agents: Pshelly
- Built D20 in a worktree (the human was running the working copy): operator layout on new and migrated folders, `TestLabAcl` rewrite, mismatch/extra-ACE handling, download progress bar, EvaluationISOs wording. 24 new unit tests, 1 new Live test. Not merged or pushed.

## 2026-12-07 (build test: missing Mount, operator access)

- Agents: consultant, Pshelly, PaulBlart
- Build test on `ZA-XPS-8940`: `-Customization` refused a plain Explorer copy on ownership, then (hand-filled folder) created Mount, downloaded both evaluation ISOs with matching hashes; a rerun was all Satisfied. The consultant added `.gitattributes` (CRLF).
- The operator can't open the admin-only folder in unelevated Explorer. PaulBlart recommended "(b) plus staging"; the human answered items 2-8 (D20); item 1 open. Customize-ISOs then hit "Access is denied" on the release files, probably from the hand-fill `icacls /T` (KNOWLEDGE.md).
- The build test failed at LabResources: the hand-filled `C:\ozo-lab` lacked `Mount`, because Git doesn't store empty folders. The human decided the script creates a missing `Mount` (D19); Pshelly added `NewLabMount` and split `EnsureLabAcl` into `TestLabAcl`, with four tests (313/313 on 7, 5.1 and -NonInteractive, exit 0; PSSA 0; the new tests fail on the old code).

## 2026-12-05 (OZO Lab rework, phase 2 step 4: Contesta's audit)

- Agents: consultant, Contesta, Pshelly, Commela
- Contesta audited the suite and proved the 2026-12-05 regression tests with eight mutants. Pshelly guarded the HelpMessage test, added count > 0 guards, and loosened the help-text tests to key phrases (D17, the human's choice); the runner now warns about skipped tests.
- Pshelly emptied `.EXTERNALMODULEDEPENDENCIES` with a test (D18, from global STATUS step 2). Commela added the `-NonInteractive` run to the README and the runner's help. Contesta's final official run: green and sound, 309/309 on 7, 5.1 and -NonInteractive.
- The human chose a build test from the local `development` branches before any release, with `C:\ozo-lab` hand-filled from a local `git archive` of OZO-Lab (global OVERVIEW.md, "Build test before release").

## 2026-12-05 (OZO Lab rework, phase 2 step 4)

- Agents: consultant, Pshelly, Commela, Lawra, PaulBlart
- PaulBlart confirmed D12 with changes (A, B, C, D, F); the human chose option 1 for B (refuse, never tighten). Pshelly built them, plus a final Catch in `Run()`, the download rename, the locked-ISO step and new URLs. PaulBlart re-checked: L2 closed; M-new became D15 (work in temp, copy out); R1 accepted (D16).
- Commela wrote the README, CHANGELOG, help and comments; Lawra the licence and terms wording and SECURITY.md. 308/308 on 7, 5.1 and 7 -NonInteractive.
- The consultant marked the onboarding plan superseded and renamed it to match the repo.

## 2026-12-05 (OZO Lab rework, phase 2 step 3a and review fixes)

- Agents: consultant, Pshelly, Dinny, Linny, PaulBlart
- `-Member` with desktop-account detection (D7, designed with Dinny), Windows Server hosts (D10, after Linny found `Microsoft-Hyper-V-All` absent on Server), the `-NonInteractive` checks, version 1.0.0 (D11).
- PaulBlart's review fixes: owner-anchored lab folder (D12), pinned release commit (D13), hashing existing ISOs, account-type limits (D14), a risk sentence in the prompt. 291/291.

## 2026-12-05 (OZO Lab rework, phase 2 step 1)

- Agents: consultant, Pshelly, PaulBlart, Linny
- Pshelly built `ozo-lab-implement-prerequisites.ps1` (merged modes, restart flow, M1 ADK check, L1-L4, L5 warning and removal command) with a Pester suite: 201/201 on 7.6.10 and 5.1; PSSA 0. Tests caught two bugs (`$PSBoundParameters.Contains()`, `Start-Process -Confirm` on 5.1).
- The human closed L5 (D7) and chose version 2.0.0 (D9); OZO 1.8.0 is published. Open: the account-parameter idea for standard users (Dinny).

## 2026-12-05 (repo created; phase 1 reviews)

- Agents: consultant, Pshelly, Linny, Dinny, Commela, Lawra, Contesta
- The human decided to merge both prerequisites scripts here (D2-D5). Repo created and seeded from the customization repo; `main` and `development` published.
- Read-only phase 1 reviews; findings in `~/Git/Orchestrator/claude/global-projects/ozo-lab/REWORK-PHASE1-REVIEW.md`. Notable: re-run trap, partial-download acceptance, ADK wait with no timeout, host IP not re-applied on re-run, and the unverified `RestartRequired` hypothesis.
- Phase 2 waits on the human's answers to STATUS.md's open questions.

## 2026-12-04

- Agents: consultant, Pshelly
- Onboarded the repo: read the README, CHANGELOG and script; ran a PSScriptAnalyzer and parser baseline (clean apart from trailing whitespace).
- Created `agents-documentation/` and the onboarding plan; recorded early findings (unbounded ADK wait, re-run trap, no download integrity checks, Hyper-V state check, swapped error messages) in KNOWLEDGE.md.
- No code or project docs changed. No test suite exists (critical).
