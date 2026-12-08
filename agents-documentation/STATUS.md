# Status

Last handoff: 2026-12-07

Part of the OZO Lab rework (decisions and release order:
`~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`; cross-repo
next steps: that folder's `STATUS.md`). This repo holds
`ozo-lab-implement-prerequisites.ps1` **1.0.0** (unreleased), which replaces
both earlier prerequisites scripts with `-Customization` and `-Installation`
modes (D2-D5). Phase 2 step 4 (docs, licensing, security, Contesta's audit)
finished 2026-12-05.

**Build test, 2026-12-07 (the human, on `ZA-XPS-8940`):** `-Customization`
passed for real from a hand-filled `C:\ozo-lab`. It refused a plain Explorer
copy on ownership, created the missing `Mount` (D19, built that day),
downloaded both evaluation ISOs and matched their pinned hashes, and a rerun
came back all Satisfied. Evidence in [KNOWLEDGE.md](KNOWLEDGE.md), "Build
test with a hand-filled lab folder". `.gitattributes` added (CRLF).

Then two problems: the operator can't open the admin-only folder in
unelevated File Explorer to edit `Builds` (design in D20, mostly decided),
and Customize-ISOs' oscdimg got "Access is denied" on the release files,
from the hand-fill `icacls` commands (KNOWLEDGE.md, Verified; corrected).

**Tests:** 313/313 on pwsh 7, 5.1 and 7 `-NonInteractive`, PSSA 0 (Pshelly,
2026-12-07, after D19). Contesta hasn't audited D19's four tests yet.
Commands in [KNOWLEDGE.md](KNOWLEDGE.md).

## Blocker

None. D20 is fully decided (staging; SIM runs as Administrator).

## Next steps

1. **Re-create `C:\ozo-lab`** (the human) with the corrected commands in
   KNOWLEDGE.md (cause **Verified** 2026-12-07: empty DACL from `/T`),
   keeping the downloaded ISOs aside; then `-Customization` (expect
   "created Mount", ISOs Satisfied) and Customize-ISOs (its STATUS).
2. **Pshelly builds D20** after that run: operator ACL on a new
   folder (added to the staging copy before the move); migration of an
   existing strictly admin-only folder; operator mismatch refused; extra
   ACEs handled as D20 says; `Mount` created admin-only; `TestLabAcl` and
   `TestAdminOnlyAcl` rewritten for the new layout. Tests that fail on the
   old code. Fold in at the same time:
   - a download progress bar (the human's request; not `Invoke-WebRequest`'s
     own, which `$ProgressPreference = "SilentlyContinue"` at `:1884`
     suppresses because it slows 5.1 badly; stream and throttle
     `Write-Progress`, silent under `-NonInteractive`);
   - EvaluationISOs says "The OZO Lab release must be extracted first" when
     the folder was *refused*; word it for that case.
   - Her nit: `EnsureLabAcl` is now called only by `Tests\Live\Live.Tests.ps1:122-165`.
3. **The elevated Live run** (`Tests\Live`; the human). If `:72` passes,
   Pshelly drops `CurrentUserSid` from the `NewSecureDirectory` post-check
   (`:1768`); note `NewLabMount` relies on it too. Run it after D20 lands.
4. **Contesta** audits and runs the suite once D20 is in, then **Commela**
   rewords the help (`:66`), README and CHANGELOG for D19 and D20 (the
   help-reading tests mean help edits need a test run, D17).
5. **Then the rest of the build test** (global STATUS) and, at release,
   global OVERVIEW step 2a: set `-LabReleaseCommit` (`:135-136`) from
   `git rev-parse v2.0.0^{commit}`, update its test, set the CHANGELOG date
   (`2026-Dec-05` rows are placeholders). After publishing, check that
   `Install-Script` pulls in OZO and OZOLogger (D18).

## Done but unverified

- The Live set has never run (ownership at creation, real junctions).
- `Mount`'s owner on disk (an unelevated read was denied, as expected).
- `-Installation` hasn't run for real yet; nor the Server path, Entra or
  Microsoft-account lookups.

## Open questions

- None.
