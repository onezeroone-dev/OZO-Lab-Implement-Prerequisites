# Status

Last handoff: 2026-12-10 (release step 2a done 2026-12-13)

**Where it stands:** the code and docs for 1.0.0 are done; what's left is the
Live run and a real `-Installation` (below). **469/469 on 7 and 5.1, PSSA 0.**

- Contesta, 2026-12-10, on the final code, D29 included: **green and sound**.
- The Live tests were edited on 2026-12-10, not run.
- Commela's third documentation pass (D26 to D29; README, SECURITY.md, help,
  comments) is done; 469/469 on 7 and 5.1 after it.

This host's `C:\ozo-lab` was made fresh on 2026-12-10; a real `-Customization`
run passed (LabResources Changed, the rest Satisfied).

Part of the OZO Lab rework (decisions and release order:
`~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`; cross-repo
next steps: that folder's `STATUS.md`). This repo holds
`ozo-lab-implement-prerequisites.ps1` **1.0.0** (unreleased), with
`-Customization` and `-Installation` modes (D2-D5).

## Blocker

None.

## Next steps

1. **Optional, low (Pshelly):** NoPropagateInherit in `TestGrant` is
   untested: non-admin operator, NoPropagateInherit variants of the
   inherit-only Modify entry (expect Changed) and the 0x116 entry (expect
   Satisfied, no `Set-Acl`).
2. **The elevated Live run** (`Tests\Live`; the human): ownership at
   creation, `Set-Acl` propagation to existing children,
   `icacls /remove:g … /T`. If `:72` passes, Pshelly drops `CurrentUserSid`
   from the `NewSecureDirectory` post-check.
3. **`-Installation`** for real, and the `-Member` prompt for a standard
   domain user elevating with domain-admin credentials on the lab client.
4. **Done 2026-12-13 (release step 2a):** `-LabReleaseCommit` pinned to
   OZO-Lab v2.0.0, `fa926cf2b1cc5788b359ee3642ac100ddc12e09f`; Contesta: 469/469
   on 7 and 5.1, PSSA 0, green and sound (LOG.md). Still to do: the CHANGELOG
   date, then merge-release and publishing. Optional (Pshelly): a unit test
   that the default SHA's first 7 digits pass `TestReleaseCommit` with the
   folder name `onezeroone-dev-OZO-Lab-<7>`, and the default is 40 hex digits. After
   publishing, check what `Install-Script` pulls in (D18; see OZO-Lab D13
   for the latest-dependency pitfall).

## Done but unverified

- The HttpClient downloader: Verified only through the evaluation ISO
  downloads; the ADK and GitHub paths haven't run for real.
- The Live set has never run.

## Open questions

None.
