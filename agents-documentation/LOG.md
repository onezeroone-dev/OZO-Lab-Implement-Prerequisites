# Session log

Newest first. Use 3–6 lines per session.

## 2026-12-05 (OZO Lab rework, phase 2 step 3a and review fixes)

- Agents: consultant, Pshelly, Dinny, Linny, PaulBlart
- `-Member` with desktop-account detection (D7, designed with Dinny), Windows Server hosts (D10, after Linny found `Microsoft-Hyper-V-All` absent on Server), the `-NonInteractive` checks, version 1.0.0 (D11).
- PaulBlart's review fixes: owner-anchored lab folder (D12), pinned release commit (D13), hashing existing ISOs, account-type limits (D14), a risk sentence in the prompt. 291/291.

## 2026-12-05 (OZO Lab rework, phase 2 step 1)

- Agents: consultant, Pshelly, PaulBlart, Linny
- Pshelly built `ozo-lab-implement-prerequisites.ps1` (merged modes, restart flow, M1 ADK check, L1-L4, L5 warning and removal command) with a Pester suite: 201/201 on 7.6.10 and 5.1; PSSA 0. Tests caught two bugs (`$PSBoundParameters.Contains()`, `Start-Process -Confirm` on 5.1).
- The human closed L5 (D7) and chose version 2.0.0 (D9); OZO 1.8.0 is published. Open: the account-parameter idea for standard users (Dinny).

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
