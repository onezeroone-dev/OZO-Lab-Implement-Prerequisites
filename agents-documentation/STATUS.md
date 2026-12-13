# Status

Last handoff: 2026-12-13

**Where it stands:** 1.0.0 is ready for merge-release. Release step 2a is
done (2026-12-13): `-LabReleaseCommit` is pinned to OZO-Lab v2.0.0 (D30),
with a test that ties the pin to the release folder check; every 1.0.0
CHANGELOG row is dated 2026-Dec-13. **470/470 on 7 and 5.1, PSSA 0;
Contesta, 2026-12-13: green and sound** (LOG.md). The Live set has never run.

Part of the OZO Lab rework (decisions and release order:
`~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`; cross-repo
next steps: that folder's `STATUS.md`). This repo holds
`ozo-lab-implement-prerequisites.ps1` **1.0.0**, with `-Customization` and
`-Installation` modes (D2-D5). OZO-Publish-PowerShell's JSON lists it as
`ozo-lab-implement-prerequisites.ps1` 1.0.0.

## Blocker

None.

## Next steps

1. **merge-release as 1.0.0** (tag `v1.0.0`, title "Version 1.0.0"), with
   OZO-Lab-Create-VMs and OZO-Lab-Customize-ISOs (global STATUS step 8).
2. **The human signs and publishes** with OZO-Publish-PowerShell
   (`-Name OZO-Lab-Implement-Prerequisites`, the RepoName). Then check what
   `Install-Script ozo-lab-implement-prerequisites` pulls in (D18; OZO-Lab
   D13 for the latest-dependency pitfall), and run `-Customization` from the
   installed copy once: LabResources must accept the v2.0.0 archive.
3. **Optional, low (Pshelly):** NoPropagateInherit in `TestGrant` is
   untested: non-admin operator, NoPropagateInherit variants of the
   inherit-only Modify entry (expect Changed) and the 0x116 entry (expect
   Satisfied, no `Set-Acl`).
4. **The elevated Live run** (`Tests\Live`; the human): ownership at
   creation, `Set-Acl` propagation to existing children,
   `icacls /remove:g … /T`. If `:72` passes, Pshelly drops `CurrentUserSid`
   from the `NewSecureDirectory` post-check.
5. **`-Installation`** for real, and the `-Member` prompt for a standard
   domain user elevating with domain-admin credentials on the lab client.

## Done but unverified

- The HttpClient downloader: Verified only through the evaluation ISO
  downloads; the ADK and GitHub paths haven't run for real.
- The Live set has never run.

## Open questions

None.
