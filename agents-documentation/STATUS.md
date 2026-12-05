# Status

Last handoff: 2026-12-05

This repo was created on 2026-12-05 to replace
`OZO-AD-Lab-Implement-Customization-Prerequisites` (Gallery 1.1.0) and
`OZO-AD-Lab-Implement-Installation-Prerequisites` (Gallery 1.1.2) with one
script, `ozo-lab-implement-prerequisites`, taking mutually exclusive
`-Customization` and `-Installation` switches (D2-D5). Its history was seeded
from the customization repo, which already did everything the installation
one did plus the ADK, the lab release and the evaluation ISOs. The code and
docs here still describe the old customization script. Phase 1 (read-only
reviews) is done; phase 2 hasn't started. There are **no tests** (critical
under the testing standard).

## Blocker

The human's answers to the open questions below, before Pshelly starts phase 2.

## Next steps

1. Ask the human the open questions below; record the answers in
   [DECISIONS.md](DECISIONS.md) and `~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`.
2. Optional, quick: confirm Pshelly's `RestartRequired` hypothesis with one
   elevated, read-only command on `ZA-XPS-8940`:
   `Get-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V-All | Select-Object State,RestartRequired`.
   If `RestartRequired` reads `Possible` or `Required` while `State` is
   `Enabled`, the old scripts never report "All prerequisites are satisfied"
   after the reboot, and the merged script must use `State` instead.
3. Brief Pshelly for phase 2 with her design in
   `~/Git/Orchestrator/claude/global-projects/ozo-lab/REWORK-PHASE1-REVIEW.md`
   (Pshelly "DESIGN prereqs" and "TEST PLAN"). Essentials: rename to
   `ozo-lab-implement-prerequisites.ps1`, new GUID and URIs (Lawra: fix them
   before the first, immutable, Gallery publish); parameter sets with no
   default; every step idempotent (fixes the re-run trap); network resolution
   by NAT prefix; zipball extracted into a fresh temp folder (works before and
   after the OZO-AD-Lab rename); `.partial` downloads; ADK timeout; mode-specific
   closing messages and links that speak to each role (D5).
4. Pshelly builds the Pester suite (layout from `OZO-Lab-Create-VMs/Tests`),
   including the regression tests named in her plan; runs it on both editions.
5. Commela (README, CHANGELOG, help; her outline is in the review) and Lawra
   (copyright `Copyright (C) 2025-2026 Andy Lievertz`, Microsoft media and ADK
   terms wording); then Contesta audits and runs the suite.

## Done but unverified

- Nothing in this repo has changed since the seed.

## Open questions for the human

- Release order: rename OZO-AD-Lab before publishing, or default the release
  URI to the old name and rely on GitHub's API redirect (unverified)?
- Add Customize-ISOs 1.1.0 (default `C:\ozo-lab`, falling back to
  `C:\ozo-ad-lab`) to the release? Without it the flow breaks.
- Both `OZO Lab NAT` and `OZO AD Lab NAT` exist: error, or pick the one
  holding 172.16.1.1? A host with only the legacy names keeps using them?
- An existing complete `C:\ozo-lab` is skipped; add `-RefreshLabResources`?
  A legacy `C:\ozo-ad-lab` is only warned about, or offer to copy its ISOs?
- ADK install timeout (30 minutes proposed); start at 1.0.0 (recommended)?
- Download integrity (ISO hashes, Authenticode on `adksetup.exe`): bring in
  PaulBlart?
- GPL wording: `GPL-2.0-only` everywhere (Lawra's recommendation) or "or later"?
