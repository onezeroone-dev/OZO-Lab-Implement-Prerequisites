# Status

Last handoff: 2026-12-05

Part of the OZO Lab rework (decisions and release order:
`~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`; cross-repo
next steps: that folder's `STATUS.md`). This repo holds
`ozo-lab-implement-prerequisites.ps1` **1.0.0**, which replaces both earlier
prerequisites scripts with mutually exclusive `-Customization` and
`-Installation` modes (D2-D5).

Phase 2 step 4 (documentation, licensing, security follow-ups) is done here:
- **PaulBlart** confirmed D12 with changes, and Pshelly built them: A (the
  move fails if the lab folder appeared during the download), B (the human
  chose to refuse a loose folder, never tighten it), C (reparse points), D
  (folders created with their ACL), F (Live tests). PaulBlart re-checked:
  **L2 is closed.** His new M-new became D15, and R1 is accepted (D16).
- **Pshelly** also: a final Catch in `Run()`, the download rename, a locked
  ISO, the canonical write-up URLs (now `ozo-lab-part-*`).
- **Commela:** README (two-role style), CHANGELOG 1.0.0, help, comments,
  Acknowledgements.
- **Lawra:** licence and terms wording, ADK terms, SECURITY.md (PaulBlart's
  accepted risks merged in). The human's choices: same-organisation ISO
  hand-over, the email stays, private vulnerability reporting is on.

**Tests:** Contesta's final official run (2026-12-05) was **green and sound**: 309/309 on pwsh 7, Windows PowerShell 5.1
and pwsh 7 `-NonInteractive`, exit 0; PSSA 0. She proved the 2026-12-05
"fails on the old code" tests with eight mutants. From her audit, Pshelly
guarded the HelpMessage test against an empty pattern, added count > 0
guards, and loosened the help-text tests to key phrases (D17). Pshelly also
emptied `.EXTERNALMODULEDEPENDENCIES` with a test (D18). Commands in
[KNOWLEDGE.md](KNOWLEDGE.md).

## Blocker

None.

## Next steps

1. **The elevated Live run** (`Tests\Live`, 11 tests; the human, before the
   build test). If `:72` passes, the new folder's owner is Administrators:
   have Pshelly drop `CurrentUserSid` from the post-check (`:1720`). If it
   fails, Pshelly adds `SetOwner(Administrators)` right after creation.
2. **Build test from the local `development` branch** (global STATUS step 1):
   with `C:\ozo-lab` hand-filled ([KNOWLEDGE.md](KNOWLEDGE.md), "Build test
   with a hand-filled lab folder"), run `-Customization` and `-Installation`
   on `ZA-XPS-8940`. Check the evaluation ISO SHA-256 pins against fresh
   downloads. On the lab client, a standard domain user who elevates with
   domain-admin credentials should see the `-Member` prompt.
3. **At release (global OVERVIEW.md, step 2a):** after the OZO-Lab `v2.0.0`
   tag exists, replace the `SET-AT-RELEASE` default of `-LabReleaseCommit`
   (`ozo-lab-implement-prerequisites.ps1:135-136`) with
   `git rev-parse v2.0.0^{commit}`, update its assertion in
   `Tests/Unit/Script.Tests.ps1`, and rerun all three runs. Set the
   CHANGELOG date (the `2026-Dec-05` rows are placeholders). After
   publishing, check that `Install-Script` pulls in OZO and OZOLogger (D18).

## Done but unverified

- Nothing has run for real: the Live set (ownership at creation,
  `SetAdministratorsOwner`, real junctions), a real ADK install through the
  check, switch, address and NAT creation, the Server path (no Server host),
  and Entra and Microsoft-account lookups (no tenant).
- That a DISM mount left under `Mount` holds junctions (why `Mount` isn't
  searched).

## Open questions

- None for the human.
