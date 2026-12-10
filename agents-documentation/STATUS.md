# Status

Last handoff: 2026-12-10

**2026-12-09:** the Builds folders are `Builds\Windows Client` and
`Builds\Windows Server` (372/372 on 7 and 5.1), so this host's `C:\ozo-lab`,
with the old names, is refused until the human makes a fresh one at the next
rebuild. 

**2026-12-10 (Pshelly):** `-LinuxISOs` downloads the Linux ISOs to
`<lab>\ISO\almalinux.iso` and `debian.iso`; the operator may edit all four
Builds folders; `-Installation` warns about missing customized Linux ISOs.
**419/419 on 7 and 5.1, PSSA 0; Contesta hasn't audited it.** The Live tests
were edited, not run. Two questions for the human are in the global project's
STATUS. Then the pins in the global `PINS.md` (confirmed by the human).

Part of the OZO Lab rework (decisions and release order:
`~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`; cross-repo
next steps: that folder's `STATUS.md`). This repo holds
`ozo-lab-implement-prerequisites.ps1` **1.0.0** (unreleased), with
`-Customization` and `-Installation` modes (D2-D5).

**Since the 2026-12-07 handoff** (details in [DECISIONS.md](DECISIONS.md)):
- **D20 built** (Pshelly, PaulBlart's design, the human's choices): the
  operator (the account `-Member` resolves) can read the lab folder and edit
  inside `Builds\Windows Client` and `Builds\Windows Server`; `Mount` is admin-only;
  existing folders are migrated; operator mismatch refused; extra ACEs:
  local admin warned, others refused with an `icacls` command. Download
  progress bar; EvaluationISOs wording for a refused folder. The Builds
  folder grant was widened to 0x116 so File Explorer's New menu offers file
  types (PaulBlart: informational, nothing to fix).
- **D21** (PaulBlart's F1/F3/F5, approved by the human): `-WinAdkPath` /
  `-LabZipPath` copies get their ACL before the move and refuse junctioned
  paths; operator identification accepts only `C:\Windows\explorer.exe`
  and refuses two accounts; downloads are https-only on every redirect hop.

**Build test (`ZA-XPS-8940`), Verified:** `-Customization` refused a plain
copy on ownership; created Mount; downloaded both evaluation ISOs with
matching hashes; migrated an existing admin-only folder ("Changed … created
Mount and let ZA-XPS-8940\aliev …"); unelevated Explorer then browsed
`C:\ozo-lab` and Notepad could edit, create and delete files in
`Builds\Windows Client`. The corrected hand-fill commands are in
[KNOWLEDGE.md](KNOWLEDGE.md).

**Tests:** 372/372 on pwsh 7, 5.1 and both with `-NonInteractive`, PSSA 0.
**Contesta (2026-12-08): green and sound**, including D22 and the test
doubles adapted to RSAT ServerManager (now on this host; KNOWLEDGE.md).
Every D22 mutant killed; `-ErrorAction Stop` at `:815` is pinned by the
static test `Tests/Unit/Script.Tests.ps1:63-72`.

## Blocker

None.

## Next steps

1. **Done (the human, 2026-12-08):** the `-Customization` rerun added the
   0x116 rights, and File Explorer's New menu in `Builds\Windows Client` offers
   file types.
2. **Done 2026-12-08:** Contesta's audit (F1-F7); the human chose refuse
   for F3 and accepted PaulBlart's junction residual as Low (D22); Pshelly
   built D22 and filled F1, F2, F4, F6; Commela's docs pass; Contesta's
   rerun green and sound. **Optional, low (Pshelly):** (a) NoPropagateInherit
   in `TestGrant` (`:1546-1552`) is untested: two tests, non-admin operator,
   NoPropagateInherit variants of the inherit-only Modify entry (expect
   Changed) and the 0x116 entry (expect Satisfied, no `Set-Acl`); (b) the
   rule that any explicit entry on an item *inside* Builds is extra isn't
   pinned (security impact nil; the human decides whether to add it);
   (c) wording: the comment at `Tests/Unit/Prerequisites.Tests.ps1:1191`
   reads backwards. **Optional (Commela):** add the 5.1 `-NonInteractive`
   command to README "Running the tests"; a comment pass on
   `SaveOperatorCopy`'s inner `If`s (`:2295-2307`). Contesta asks that
   mutant IDs be recorded in LOG.md with each audit.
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

- None.
