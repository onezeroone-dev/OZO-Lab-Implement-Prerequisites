# Status

Last handoff: 2026-12-10

**2026-12-10 (Pshelly):** `-Installation` only warns about missing default
custom ISOs, so a Linux-only lab works, while an explicit `-CustomISOPaths`
that doesn't exist stays an error (D25). No lab switches here (D24). The
closing message offers `-AD`, `-Linux` or both. Pins raised to OZO 1.9.1 and
OZOLogger 1.2.1. Earlier that day: `-LinuxISOs`, and four editable Builds
folders. **424/424 on 7 and 5.1, PSSA 0; Contesta, 2026-12-10: green and sound** for
everything changed since 2026-12-08, with eight tests worth adding.
The Live tests were edited, not run.

This host's `C:\ozo-lab` has the old Builds folder names and is refused until
the human makes a fresh one at the next rebuild.

Part of the OZO Lab rework (decisions and release order:
`~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`; cross-repo
next steps: that folder's `STATUS.md`). This repo holds
`ozo-lab-implement-prerequisites.ps1` **1.0.0** (unreleased), with
`-Customization` and `-Installation` modes (D2-D5).

## Blocker

None.

## Next steps

1. **Pshelly:** add the eight tests in
   [CONTESTA-2026-12-10.md](CONTESTA-2026-12-10.md), best first, and its two
   small items. Then Contesta checks them.
   **PaulBlart:** its one question.
2. **Optional, low (Pshelly):** (a) NoPropagateInherit in `TestGrant` is
   untested: non-admin operator, NoPropagateInherit variants of the
   inherit-only Modify entry (expect Changed) and the 0x116 entry (expect
   Satisfied, no `Set-Acl`); (b) wording: a comment in
   `Tests/Unit/Prerequisites.Tests.ps1` (near `:1191`) reads backwards.
   **Commela:** why a Linux-only operator downloads the Windows ISOs too (it
   leaves them ready for the other lab); the 5.1 `-NonInteractive` command in
   "Running the tests"; a comment pass on `SaveOperatorCopy`.
3. **The elevated Live run** (`Tests\Live`; the human): ownership at
   creation, `Set-Acl` propagation to existing children,
   `icacls /remove:g … /T`. If `:72` passes, Pshelly drops `CurrentUserSid`
   from the `NewSecureDirectory` post-check.
4. **`-Installation`** for real, and the `-Member` prompt for a standard
   domain user elevating with domain-admin credentials on the lab client.
5. **At release** (global OVERVIEW step 2a): set `-LabReleaseCommit` from
   `git rev-parse v2.0.0^{commit}`, update its test, CHANGELOG date. After
   publishing, check what `Install-Script` pulls in (D18; see OZO-Lab D13
   for the latest-dependency pitfall).

## Done but unverified

- The HttpClient downloader: Verified only through the evaluation ISO
  downloads; the ADK and GitHub paths haven't run for real.
- The Live set has never run.

## Open questions

- D26: re-accept `SaveOperatorCopy`'s check-then-move race (Low), as the human
  did for Customize-ISOs? The consultant recommends yes.
