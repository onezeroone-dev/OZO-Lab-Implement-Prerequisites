# Status

Last handoff: 2026-12-19

**Released: v1.0.3** (2026-12-19, PR #4, merge `6cb2f6a`, https://github.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites/releases/tag/v1.0.3): the exit-0 fix (D33). **Not yet on the PowerShell Gallery**: the human publishes with OZO-Publish-PowerShell 2.1.1, then the consultant checks the Gallery itself. Contesta audited it green (504 passed, 2 skipped, all four commands).

Before it: **v1.0.2** (2026-12-19, PR #3, merge `6547462`, https://github.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites/releases/tag/v1.0.2; **on the PowerShell Gallery, signed and verified** 2026-12-19: `-VerifyOnly` Verified and the consultant's nupkg check passed) (the human approved folding in
the Confirm fix, 2026-12-19): the default OZO-Lab release is v2.1.0
(`5cdc0b7cb2ac81e01b386aa09974b8e19b5c6605`), and 5.1's per-folder
"Create Directory" prompts during `-Customization` are fixed (D32).
**Contesta's audit (2026-12-19, two runs): green and sound,** 496 passed and
2 skipped (RQ4) on 7.6.11 and 5.1, also `-NonInteractive`; PSSA 0; every
mutant caught (LOG.md). Commela reviewed the CHANGELOG rows and D32.

Before it: v1.0.1 (2026-12-18, signed and
verified). 1.0.0 before it. The Live set has never run.

Part of the OZO Lab rework (decisions and release order:
`~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`; cross-repo
next steps: that folder's `STATUS.md`).

## Blocker

None.

## Next steps

1. **Publish 1.0.3 (the human), then verify on the Gallery (the consultant):** with OZO-Publish-PowerShell 2.1.1 (its first live run; its exit code alone isn't proof). Check `Find-Script ozo-lab-implement-prerequisites` shows 1.0.3, and the package is signed.
2. **Done:** 1.0.2 published and verified (2026-12-19).
3. **The human rebuilds the AD lab from the Gallery** (OZO-Lab STATUS, step
   2): that run is the first real test of the v2.1.0 default and of the
   Confirm fix (run `-Customization` in Windows PowerShell 5.1: no per-folder
   prompts expected).
4. **Optional, Pshelly (Contesta's note, 2026-12-19):** an AST test that the
   script never sets `$global:ConfirmPreference` (today only the breakage
   it would cause catches it).
5. **The elevated Live run** (`Tests\Live`; the human): ownership at
   creation, `Set-Acl` propagation to existing children,
   `icacls /remove:g … /T`, the ADK check through
   `Test-OZOMicrosoftSignature` against real installers. If `:72` passes,
   Pshelly drops `CurrentUserSid` from the `NewSecureDirectory` post-check.
6. **`-Installation`** for real, and the `-Member` prompt for a standard
   domain user elevating with domain-admin credentials on the lab client.
7. **Optional, low (Pshelly):** NoPropagateInherit in `TestGrant` is
   untested: non-admin operator, NoPropagateInherit variants of the
   inherit-only Modify entry (expect Changed) and the 0x116 entry (expect
   Satisfied, no `Set-Acl`).
8. **D32 Revisit:** `Expand-Archive` can still ask once, for the zip, if the
   global `$ConfirmPreference` is Medium or Low; replacing it with
   `ZipFile::ExtractToDirectory` would end that (needs a path-traversal
   test).

## Done but unverified

- `Save-OZODownload` has run only under mocks here; the 2026-12-19 public
  rebuild ran 1.0.1's `-Customization` for real (it worked, with the Confirm
  prompts).
- The Live set has never run.

## Open questions

None.
