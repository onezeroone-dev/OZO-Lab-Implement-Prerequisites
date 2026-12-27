# Status

Last handoff: 2026-12-26, fourth session (v1.0.5 released, on the Gallery and verified; the install test from the real Gallery passed; Contesta's findings fixed by Pshelly in the tests and the runner, **her official run on that state is still owed**)

**Released: v1.0.4** (2026-12-25, PR #5, https://github.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites/releases/tag/v1.0.4; **on the PowerShell Gallery, signed and verified** the same day: the consultant's nupkg check passed, LOG.md): `-LabReleaseUri`/
`-LabReleaseCommit` default to OZO-Lab **v2.1.1**
(`a3c9e77aa3532a792abcd0755fafd15abe585051`, checked against the tag and
`git ls-remote`; its DC installs OZOFiles 1.4.0), user agent
`ozo-lab-implement-prerequisites/1.0.4`, and **GPL-3.0-only** (LICENSE,
`.COPYRIGHT`, `.NOTES`, README). **Contesta's official run: green and sound**
(2026-12-25, after Pshelly closed her licence-test finding): 506 passed,
2 skipped (RQ4 on 5.1, by design) on pwsh 7.6.11 and 5.1, also
`-NonInteractive`; PSSA 0; every pin, version and licence mutant killed
(LOG.md). The 1.0.4 default download path is not yet run for real.

**Released: v1.0.3** (2026-12-19, PR #4, https://github.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites/releases/tag/v1.0.3): the exit-0 fix. An exception escaping the runner (`::new()` or `Run()`, e.g. the logger's `Write` throwing) made a `-File` run exit 0; `# MAIN` is now a `Try`/`Catch` that writes any results, sets exit 1 and rethrows (D33; the human chose exit 1 even when only the final log write fails). **On the PowerShell Gallery, signed and verified** 2026-12-19: the human published with OZO-Publish-PowerShell 2.1.1 (its first live run); `-VerifyOnly` "Verified" (exit 0), and the consultant's nupkg check passed (id and version 1.0.3, dependencies OZO 1.10.0, OZOFiles 1.3.0, OZOLogger 1.2.1, signature Valid and timestamped, signed file = `git archive` of `v1.0.3` + CRLF + signature block). **Contesta's audit: green and sound**; final run 504 passed, 2 skipped (RQ4 on 5.1) on 7.6.11 and 5.1, also `-NonInteractive`; PSSA 0; every mutant killed after Pshelly's follow-up tests (LOG.md). Commela reviewed the wording.

Before it: v1.0.2 (2026-12-19, OZO-Lab v2.1.0 default and the 5.1 Confirm fix, D32), v1.0.1 (2026-12-18), 1.0.0. All signed and verified on the Gallery. The Live set has never run.

Part of the OZO Lab rework (decisions and release order:
`~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`; cross-repo
next steps: that folder's `STATUS.md`).

## Blocker

None.

## Next steps

**v1.0.5 is released on GitHub (2026-12-26, fourth session: PR #6, merge `03332d2`, https://github.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites/releases/tag/v1.0.5); **on the PowerShell Gallery, signed and verified** the same day (the consultant's nupkg check passed: dependencies `[1.11.0]`, `[1.2.2]`, `[1.4.0]`, signature, script equal to the tag; LOG.md). **Install test from the real Gallery passed** on the lab client (Windows PowerShell 5.1: `Install-Script`, and `Install-PSResource -Reinstall` with PSResourceGet 1.3.1; LOG.md).** The script requires exactly OZO 1.11.0, OZOLogger **1.2.2** and OZOFiles 1.4.0 (DECISIONS.md, D35 and D36). The README relies on `Install-Script` and has one PSResourceGet sentence (plan decision 10). The test runner exits 1 on any failure, not the failure count, and prints the skip and failure counts (D37, the human). **Contesta's official run: green and sound** (2026-12-26): 567 passed, 6 skipped, exit 0 on 7 and 64-bit 5.1; 190 passed, 0 skipped from 32-bit 5.1 (`Requires`, `Script` and `Runner` test files); PSSA 0; 21 of 21 mutants killed (LOG.md). Report: `~/Git/Orchestrator/claude/reviews/2026-12-26-contesta-ozo-lab-implement-prerequisites-1.0.5-pin-1.2.2.md`. The six skips are the OZO and OZOFiles 5.1 refusal cases: those exact versions are installed for all users on `ZA-XPS-8940`. OZOLogger 1.2.2 is not installed there, so its refusal cases run; once it is, the count is 9.

- **Release 1.0.5** (`merge-release` on the human's go; the human publishes; the consultant verifies the package: dependencies `[1.11.0]`, `[1.2.2]`, `[1.4.0]`, also spelled `[1.11.0, 1.11.0]`; signature; script equal to the tag). Then the clean-VM install from the real Gallery (`~/Git/Orchestrator/claude/global-projects/ozo-lab/STATUS.md`, step 8).
- **Next step 1: Contesta's official run** of the post-release test fixes (Pshelly, 2026-12-26; tests, runner and KNOWLEDGE.md only, the script is unchanged from `v1.0.5`): `Tests/Invoke-UnitTests.ps1` takes `-Path` (default unchanged), `Tests/Unit/Runner.Tests.ps1` has 13 tests (was 7: five for `-Path`, one for a skip with no reason), and the 32-bit command in KNOWLEDGE.md goes through the runner, three runs chained with `&&`. Pshelly's own runs, not yet Contesta's: 573 passed, 6 skipped, exit 0 on 7 and 64-bit 5.1; 196 passed (67 + 116 + 13), 0 skipped from 32-bit; PSSA 0. Her mutants, all on 7 in a scratch copy: OLD (the released runner: the five `-Path` tests fail), M1 (`$Reason = ""`), M2 (`-replace` without `|$`), M3 (`-Path` ignored), M4 (no default folder), M5 (no result read as a pass): all fail as they should. Brief Contesta with her report ~/Git/Orchestrator/claude/reviews/2026-12-26-contesta-ozo-lab-implement-prerequisites-1.0.5-pin-1.2.2.md (Status: Open) and ask for 256 failures through `-Path` from 32-bit 5.1 read in Git Bash. A nit left: with no test files found, the runner's `Failed:` line prints blank numbers.
- **Open question for the human (Pshelly, 2026-12-26, should fix; the script is not changed):** from 32-bit Windows PowerShell, `-Member` fails with "Unable to find the account", the wrong reason: 32-bit 5.1 on 64-bit Windows has no `Microsoft.PowerShell.LocalAccounts` module, so `Get-LocalUser` (`ozo-lab-implement-prerequisites.ps1:476`, reached from `:366`; the `Catch` at `:447-452`) is CommandNotFound. Options: refuse 32-bit with a plain message, relaunch 64-bit (model: `ozo-windows-event-log-provider-setup.ps1`), or accept it. This is the cause of the 17 `Prerequisites.Tests.ps1` failures from 32-bit 5.1 (13 under "-Member", 3 under another account's Downloads folder, 1 static); they are left failing because they are true (KNOWLEDGE.md, "Environment and commands"). Not checked: whether the rest of the script works from 32-bit.
- **For Commela, not yet read:** the runner's `.PARAMETER Path` and `.EXAMPLE`, the new comments and test names in `Tests/Unit/Runner.Tests.ps1`, the runner and 32-bit bullets in KNOWLEDGE.md; whether the README's "Running the tests" should mention `-Path`.
- **Not yet read by Commela:** the runner's help and comments, `Tests/Unit/Runner.Tests.ps1`, the README's runner sentence ("Otherwise it exits with `1`...") and D37, all written after her pass of 2026-12-26.
- **Open, Low (PaulBlart L1, review of 1.0.1 to 1.0.5):** `-LabReleaseUri` isn't checked for https (the script's `Invoke-RestMethod` call for the release's details), though D21 F5 and the CHANGELOG's 1.0.0 rows say every download is. Recorded in THREAT-MODEL.md, "Noted, no change". His recommendation, taken: add the check at the next behaviour-changing release, with Pshelly's opinion first, and say it in that release's CHANGELOG row; a DECISIONS entry correcting D21 F5 is still owed. Report: `~/Git/Orchestrator/claude/reviews/2026-12-26-paulblart-ozo-lab-implement-prerequisites-1.0.1-to-1.0.5.md`.


**From the threat model session of 2026-12-26** (documentation only; these come before the numbered steps below):

- **Security review, scoped to the diff 1.0.1 to 1.0.4** (the human, 2026-12-26; PaulBlart, round one): `git diff d3db8e1 HEAD -- ozo-lab-implement-prerequisites.ps1` (49 lines added, 30 removed: two release-pin moves, `Expand-Archive` without `-Confirm`, the exit code on an escaped error, licence and version strings), plus `-LabReleaseUri` at `:1048` (no https check; D21 F5). Brief him with [THREAT-MODEL.md](THREAT-MODEL.md) and the shared model. The full review waits for the next release that changes behaviour.
- **Commela:** match `SECURITY.md` to the agreed [THREAT-MODEL.md](THREAT-MODEL.md) (agreed 2026-12-26). The points to check are in `~/Git/Orchestrator/claude/reviews/2026-12-26-paulblart-ozo-lab-implement-prerequisites-member-model.md`, "For Commela".
- **Record slips to fix (documentation only):** the report's "The record against itself and the code" (D30 names the v2.0.0 pin; D20 and D22 say two `Builds` folders, the code gives four; D31 still reads "Open").

1. **Optional later:** a `-Customization` run that downloads v2.1.1 by
   default (1.0.4 is released and verified on the Gallery, 2026-12-25).
2. **Optional, Pshelly (Contesta's note, 2026-12-19):** an AST test that the
   script never sets `$global:ConfirmPreference` (today only the breakage
   it would cause catches it).
3. **The elevated Live run** (`Tests\Live`; the human): ownership at
   creation, `Set-Acl` propagation to existing children,
   `icacls /remove:g … /T`, the ADK check through
   `Test-OZOMicrosoftSignature` against real installers. If `:72` passes,
   Pshelly drops `CurrentUserSid` from the `NewSecureDirectory` post-check.
4. **`-Installation`** for real, and the `-Member` prompt for a standard
   domain user elevating with domain-admin credentials on the lab client.
5. **Optional, low (Pshelly):** NoPropagateInherit in `TestGrant` is
   untested: non-admin operator, NoPropagateInherit variants of the
   inherit-only Modify entry (expect Changed) and the 0x116 entry (expect
   Satisfied, no `Set-Acl`).
6. **D32 Revisit:** `Expand-Archive` can still ask once, for the zip, if the
   global `$ConfirmPreference` is Medium or Low; replacing it with
   `ZipFile::ExtractToDirectory` would end that (needs a path-traversal
   test).

## Done but unverified

- `Save-OZODownload` has run only under mocks here; the 2026-12-19 public
  rebuild ran 1.0.1's `-Customization` for real (it worked, with the Confirm
  prompts).
- The Live set has never run.
- 1.0.3's error path (exit 1 after an escaped exception) has run only in test children with a fake logger, never on a real host.

## Open questions

None.
