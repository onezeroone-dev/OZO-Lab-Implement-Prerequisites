# Status

Last handoff: 2026-12-26, fifth session (Contesta's official run of the post-release test fixes: green and sound; Commela's wording applied; 32-bit Windows PowerShell will be refused, D38, not built)

**Released: v1.0.5** (2026-12-26, PR #6, merge `03332d2`,
https://github.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites/releases/tag/v1.0.5;
**on the PowerShell Gallery, signed and verified** the same day, and the
install test from the real Gallery passed, LOG.md): exact module versions,
OZO 1.11.0, OZOLogger 1.2.2 and OZOFiles 1.4.0 (D35, D36). Defaults to OZO-Lab
v2.1.1; that default download path is not yet run for real. Earlier releases:
[HISTORY.md](HISTORY.md).

**Contesta: green and sound** (2026-12-26, after the release; the script is
identical to `v1.0.5`): 573 passed, 6 skipped, exit 0 on 7 and 64-bit 5.1;
196 passed, 0 skipped from 32-bit 5.1 (three files); PSSA 0. The six skips are
the OZO and OZOFiles 5.1 refusal cases, because those exact versions are
installed for all users on `ZA-XPS-8940`; once OZOLogger 1.2.2 is too, the
count is 9. Report:
`~/Git/Orchestrator/claude/reviews/2026-12-26-contesta-ozo-lab-implement-prerequisites-post-1.0.5-test-fixes.md`.
After her run the consultant applied Commela's wording (comments, help and one
test name). The Live set has never run.

Part of the OZO Lab rework (decisions and release order:
`~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`; cross-repo
next steps: that folder's `STATUS.md`).

## Blocker

None.

## Next steps

- **Next step 1, Pshelly: the next behaviour-changing release.** Start it when
  the human wants a release cycle; nothing is built.
  - **Refuse 32-bit Windows PowerShell on 64-bit Windows** (D38, the human,
    2026-12-26): the first check, before any change, with a plain message and
    exit 1. The 17 `Prerequisites.Tests.ps1` failures from 32-bit 5.1 come
    from the same cause (KNOWLEDGE.md, "Environment and commands").
  - The https check on `-LabReleaseUri` (next bullet).
  - Then PaulBlart's full review.
- **Pshelly, low, tests only (Contesta's four findings, 2026-12-26; can ride
  with step 1):**
  1. Nothing tests that the default run leaves `Tests\Live` out (her C3).
  2. The `-Path` tests (`Tests/Unit/Runner.Tests.ps1`) use absolute paths
     only; add a relative one, as the documented command has (her C4).
  3. The runner exits 0 when no test ran (a file with no tests, or any other
     `.ps1`, given to `-Path`). **Decided (the consultant):** exit 1 when
     `TotalCount` is 0, because a run of nothing must not read as a pass; fix
     the blank numbers on the `Failed:` line with it.
  4. The skip-warning test fails on 64-bit 5.1 in a 60-column console,
     because the warning wraps; flatten white space, as the no-reason test does.
  Note only: the runner's refusal of an elevated session has no test.
- **Open, Low (PaulBlart L1, review of 1.0.1 to 1.0.5):** `-LabReleaseUri` isn't checked for https (the script's `Invoke-RestMethod` call for the release's details), though D21 F5 and the CHANGELOG's 1.0.0 rows say every download is. Recorded in THREAT-MODEL.md, "Noted, no change". His recommendation, taken: add the check at the next behaviour-changing release, with Pshelly's opinion first, and say it in that release's CHANGELOG row; a DECISIONS entry correcting D21 F5 is still owed. Report: `~/Git/Orchestrator/claude/reviews/2026-12-26-paulblart-ozo-lab-implement-prerequisites-1.0.1-to-1.0.5.md`.


**From the threat model session of 2026-12-26** (documentation only; these come before the numbered steps below):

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
