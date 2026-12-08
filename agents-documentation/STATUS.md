# Status

Last handoff: 2026-12-08

Part of the OZO Lab rework (decisions and release order:
`~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`; cross-repo
next steps: that folder's `STATUS.md`). This repo holds
`ozo-lab-implement-prerequisites.ps1` **1.0.0** (unreleased), with
`-Customization` and `-Installation` modes (D2-D5).

**Since the 2026-12-07 handoff** (details in [DECISIONS.md](DECISIONS.md)):
- **D20 built** (Pshelly, PaulBlart's design, the human's choices): the
  operator (the account `-Member` resolves) can read the lab folder and edit
  inside `Builds\Client` and `Builds\Server`; `Mount` is admin-only;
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
`Builds\Client`. The corrected hand-fill commands are in
[KNOWLEDGE.md](KNOWLEDGE.md).

**Tests:** 365/365 on pwsh 7, 5.1 and both with `-NonInteractive`, PSSA 0
(Pshelly, 2026-12-08). Contesta's audit (2026-12-07, 361 tests): **green and
sound**; her gaps were filled (File.Move no-overwrite test). The 0x116 tests
aren't audited yet.

## Blocker

None.

## Next steps

1. **The human reruns `-Customization`** on the existing `C:\ozo-lab`: it
   should report Changed (adding the 0x116 rights); then File Explorer's
   New menu in `Builds\Client` should offer file types (Inferred; only a
   forum source). A second run should be Satisfied.
2. **Contesta** runs and audits the 0x116 tests; **Commela** reviews the
   help (`-LabPath` is long), README operator-access table, the F1/F3
   sentences.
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
