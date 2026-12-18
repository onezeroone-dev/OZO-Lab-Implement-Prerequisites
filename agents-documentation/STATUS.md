# Status

**Released: v1.0.1** (2026-12-18, PR #2, merge `35585cb`, https://github.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites/releases/tag/v1.0.1),
consolidation Phase 4. **On the PowerShell Gallery, signed and verified**
(2026-12-18): the human published it with OZO-Publish-PowerShell 2.0.2; the
tool's `-VerifyOnly` says Verified, and the consultant's nupkg check passed
(id, version, Valid Sectigo signature with timestamp, script equal to the tag).

Last handoff: 2026-12-16

**Where it stands:** 1.0.1 on `development` (consolidation plan 1, Phase 2,
D31): the script uses the OZO 1.10.0 and OZOFiles 1.3.0 functions instead of
its own copies. **Contesta's audit (2026-12-16, HEAD 7496361): green and
sound, 491/491 on 7.6.11 and 5.1 (also `-NonInteractive`), PSSA 0; 9 of 10
mutants killed**, one missing test and one fragile skip (LOG.md). 1.0.0 is
released (v1.0.0). The Live set has never run.

Part of the OZO Lab rework (decisions and release order:
`~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`; cross-repo
next steps: that folder's `STATUS.md`). This repo holds
`ozo-lab-implement-prerequisites.ps1` **1.0.1**, with `-Customization` and
`-Installation` modes (D2-D5).

## Blocker

1.0.1 can't be published before OZO 1.10.0 and OZOFiles 1.3.0 are on the
PowerShell Gallery: `#Requires` refuses older modules.

## Next steps

1. **Pshelly**, from Contesta's audit (LOG.md): a test that sends a real
   `New-OZODirectoryWithSecurity` link refusal (ID
   `OZOFilesParentIsLink,New-OZODirectoryWithSecurity`) through the release
   or `Mount` catch (mutant M3 survived); make RQ4's probe fail rather than
   skip when it errors. Then Contesta reruns.
2. After OZO 1.10.0 and OZOFiles 1.3.0 are published: merge-release 1.0.1,
   then the human signs and publishes (OZO-Publish-PowerShell, `-Name
   OZO-Lab-Implement-Prerequisites`; update its JSON to 1.0.1).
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

## Done but unverified

- `Save-OZODownload` in this script has run only under mocks; a real
  `-Customization` run (lab VM) should exercise the ADK, GitHub and ISO
  downloads.
- The Live set has never run.

## Open questions

None. PaulBlart's 1.0.1 review (e2170d0) answered the four questions with no
change needed; L1 and I1 are fixed (LOG.md). Contesta's two audit findings
(M3 test, RQ4 probe) are fixed (LOG.md, 2026-12-16).
