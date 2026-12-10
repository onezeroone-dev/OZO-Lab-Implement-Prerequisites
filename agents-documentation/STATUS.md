# Status

Last handoff: 2026-12-10

**2026-12-10 (Pshelly):** `-Installation` only warns about missing default
custom ISOs, so a Linux-only lab works, while an explicit `-CustomISOPaths`
that doesn't exist stays an error (D25). No lab switches here (D24). The
closing message offers `-AD`, `-Linux` or both. Pins raised to OZO 1.9.1 and
OZOLogger 1.2.1. Earlier that day: `-LinuxISOs`, and four editable Builds
folders. **446/446 on 7 and 5.1, PSSA 0**
(Contesta, 2026-12-10): green and sound. The tests she asked for are in, she
checked them, and no mutant survived (IDs in LOG.md). The internal `EnsureLabAcl` method, used only by the Live tests, is
gone; they call `TestLabAcl`.
The Live tests were edited, not run. Commela's second documentation pass is
done (README, help, comments); 446/446 on 7 and 5.1 after it.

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
4. **At release** (global OVERVIEW step 2a): set `-LabReleaseCommit` from
   `git rev-parse v2.0.0^{commit}`, update its test, CHANGELOG date. After
   publishing, check what `Install-Script` pulls in (D18; see OZO-Lab D13
   for the latest-dependency pitfall).

## Done but unverified

- The HttpClient downloader: Verified only through the evaluation ISO
  downloads; the ADK and GitHub paths haven't run for real.
- The Live set has never run.

## Open questions

For the human:

1. **Permissions kept by a moved file (PaulBlart, Low; he'd fix it before
   release; not built).** `TestLabAcl` and `GetExplicitAllowRules` read only
   explicit permissions on items below the root. A same-volume move keeps the
   old parent's entries flagged inherited, so an ISO moved in from a loose
   folder keeps, for example, "Authenticated Users: Modify" and passes the
   check. A local user could then swap it after the hash check.
   - **Fix:** also check inherited Allow entries on every item but the root
     and `Mount`'s contents. Accept Administrators, SYSTEM, the operator's
     SID, and OWNER RIGHTS inside `Builds`. Another local admin warns; anyone
     else is refused, with a message that suggests
     `icacls "<item>" /reset /T /C` (never on the root or `Mount`).
   - It would be a new refusal for operators, so the human decides. If
     accepted instead, the README's "If the folder already exists" section needs "copy files in rather than move
     them".
2. **Owner of items inside the lab folder (PaulBlart, Informational; D12's
   note).** Optional hardening: check the owner of `Builds`, its four folders,
   `ISO`, `WIM`, `WIM`'s direct subfolders and `Mount`. Not checking is
   intended today.
3. **D26's race is worse than recorded** (PaulBlart; DECISIONS.md D26): fix
   (the operator gets read, not Full Control, on the saved file) or re-accept?
   SECURITY.md's wording for it is there too.
4. **`-Installation`** looks for the custom ISOs in the elevated account's
   Downloads (`:169`). Use the desktop account's, as Create-VMs (D24) and
   Customize-ISOs do (recommended)?
