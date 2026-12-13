# Plan

## Goal

The script is understood, reviewed, documented to the house standard and covered by an automated Pester suite that runs on a normal workstation with every download and system change mocked, with Gallery users unaffected (backwards compatibility kept).

## Milestones

Legend: `[x]` done · `[~]` in progress · `[ ]` pending · `[-]` dropped

- [x] **M1: Understand the project**: behaviour, download sources, dependencies (OZO, OZOLogger, ADK), place in the lab sequence, re-run expectations. Started 2026-12-04 (first read done). Plan: [plans/ozo-lab-implement-prerequisites-onboarding-plan-1.md](plans/ozo-lab-implement-prerequisites-onboarding-plan-1.md), section (a). Done 2026-12-05 through the phase 1 reviews.
- [x] **M2: Initial code review**: Pshelly's review grouped must fix / should fix / consider, with PSScriptAnalyzer results. Plan section (b). Done 2026-12-05 (Pshelly, phase 1 review; PSScriptAnalyzer 1.25.0: 0 findings, weak evidence because the logic is in classes).
- [-] **M3: Comments and documentation pass with Commela**: house comment style, help and README accuracy. Plan section (c). Commela's review done 2026-12-05; folded into M7, where she writes the docs for the merged script.
- [-] **M4: Automated test suite**: none exists (critical). Pester unit suite with mocks, plus a separate opt-in live set. Plan section (d). Folded into M6 on 2026-12-05: the suite is written for the merged script.

## Plan variants

| Plan file | Status | Notes |
|---|---|---|
| `plans/ozo-lab-implement-prerequisites-onboarding-plan-1.md` | Superseded | Onboarding plan written by Pshelly 2026-12-04 for the customization script (as `ozo-ad-lab-implement-customization-prerequisites-onboarding-plan-1.md`); never approved, superseded by the merge on 2026-12-05 |

## Merge into OZO Lab Implement Prerequisites (from 2026-12-05)

Goal: one Gallery script with `-Customization` and `-Installation` modes, replacing both earlier scripts (D2-D5). M4 (tests) is now part of M6. Release order: `~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`.

- [x] **M5: Seed and phase 1 reviews.** Seeded 2026-12-05; findings in `~/Git/Orchestrator/claude/global-projects/ozo-lab/REWORK-PHASE1-REVIEW.md`.
- [x] **M6: Merged script and Pester suite** (Pshelly). Done 2026-12-05 after the -Member, Server-host and review-fix rounds: 291/291 on 7, 5.1 and 7 `-NonInteractive`; PSSA 0. History: Built 2026-12-05: 201/201 on 7.6.10 and 5.1, PSSA 0. Left: the `v2.0.0` tag pin, and D7's account parameter.
- [x] **M7: Docs and licensing** (Commela, Lawra). Done 2026-12-05: README, CHANGELOG, help, comments, licence and terms wording, SECURITY.md. PaulBlart confirmed D12 with changes; Pshelly built them (A-D, F) plus D15; PaulBlart re-checked and closed L2. 308/308 on three runs.
- [~] **M8: Contesta audit**, then a real run on a host. Audit done 2026-12-05: green and sound, 309/309 on 7, 5.1 and -NonInteractive. The real run is pending.
- [ ] **M9: Release 1.0.0** (D11), per the OZO Lab release order.
