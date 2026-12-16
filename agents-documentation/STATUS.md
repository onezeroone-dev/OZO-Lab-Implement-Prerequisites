# Status

Last handoff: 2026-12-16

**Where it stands:** 1.0.1 on `development` (consolidation plan 1, Phase 2,
D31): the script uses the OZO 1.10.0 and OZOFiles 1.3.0 functions instead of
its own copies. **485/485 on 7.6.11 and 5.1 (also `-NonInteractive`), PSSA 0**
(Pshelly, 2026-12-16; not yet audited by Contesta). 1.0.0 is released
(v1.0.0). The Live set has never run.

Part of the OZO Lab rework (decisions and release order:
`~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`; cross-repo
next steps: that folder's `STATUS.md`). This repo holds
`ozo-lab-implement-prerequisites.ps1` **1.0.1**, with `-Customization` and
`-Installation` modes (D2-D5).

## Blocker

1.0.1 can't be published before OZO 1.10.0 and OZOFiles 1.3.0 are on the
PowerShell Gallery: `#Requires` refuses older modules.

## Next steps

1. **Contesta** audits the 1.0.1 suite; **PaulBlart** answers the open
   questions below; **Commela** reviews the README and CHANGELOG changes.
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

- **PaulBlart / the human:** a linked or uncheckable *Downloads* folder stays
  a warning with the step Satisfied (D31); should it fail the step instead?
- **PaulBlart:** confirm the new refusals (issuer named in the signer
  message; an unreadable signature is a refusal) and that admin-only parents
  created by `-CreateParents` for a new `-LabPath` are acceptable.
