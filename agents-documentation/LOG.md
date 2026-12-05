# Session log

Newest first. Use 3–6 lines per session.

## 2026-12-05 (repo created; phase 1 reviews)

- Agents: consultant, Pshelly, Linny, Dinny, Commela, Lawra, Contesta
- The human decided to merge both prerequisites scripts here (D2-D5). Repo created and seeded from the customization repo; `main` and `development` published.
- Read-only phase 1 reviews; findings in `~/Git/Orchestrator/claude/global-projects/ozo-lab/REWORK-PHASE1-REVIEW.md`. Notable: re-run trap, partial-download acceptance, ADK wait with no timeout, host IP not re-applied on re-run, and the unverified `RestartRequired` hypothesis.
- Phase 2 waits on the human's answers to STATUS.md's open questions.

## 2026-12-04

- Agents: consultant, Pshelly
- Onboarded the repo: read the README, CHANGELOG and script; ran a PSScriptAnalyzer and parser baseline (clean apart from trailing whitespace).
- Created `agents-documentation/` and the onboarding plan; recorded early findings (unbounded ADK wait, re-run trap, no download integrity checks, Hyper-V state check, swapped error messages) in KNOWLEDGE.md.
- No code or project docs changed. No test suite exists (critical).
