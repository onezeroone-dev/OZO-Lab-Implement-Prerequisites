# Agent documentation: OZO Lab Implement Prerequisites

A single interactive PowerShell script to be published to the PowerShell Gallery as `ozo-lab-implement-prerequisites`. It prepares a Windows Hyper-V host for the OZO Lab. `-Installation` enables Hyper-V, adds an account to Hyper-V Administrators, creates (or finds) the lab switch and NAT, and checks for the custom ISOs. `-Customization` does the shared steps, then installs the Windows ADK Deployment Tools, downloads and extracts the lab release to `C:\ozo-lab`, and downloads the Windows evaluation ISOs and the Linux ISOs. It replaces `OZO-AD-Lab-Implement-Customization-Prerequisites` and `OZO-AD-Lab-Implement-Installation-Prerequisites` (decided 2026-12-05, D2-D5). Its history was seeded from the customization repo on 2026-12-05.

These files carry project state between sessions. They're written for an
agent, but they're readable by the operator. They're maintained by the
`handoff` skill.

## Reading order for a new session

1. [STATUS.md](STATUS.md): where things stand and what to do next. Start here.
2. [PLAN.md](PLAN.md): goals and milestones, done and pending.
3. [KNOWLEDGE.md](KNOWLEDGE.md): facts, commands, pitfalls and expertise.
4. [DECISIONS.md](DECISIONS.md): why things are the way they are.
5. [THREAT-MODEL.md](THREAT-MODEL.md): what is in and out of scope for security, and the accepted risks. Read it before a security review or a change to `SECURITY.md`.
6. [SOURCES.md](SOURCES.md): research references.
7. [LOG.md](LOG.md): session history, if you need more context.

Approved plans are kept in [plans/](plans/), named
`<project>-<subject>-plan-<variant>.md`.

## Other project docs

- [../README.md](../README.md): user-facing description, parameters and usage.
- [../CHANGELOG.md](../CHANGELOG.md): release history (1.0.0, the first release under this name).
- [../SECURITY.md](../SECURITY.md): how to report a vulnerability, and the accepted risks.
- [../ozo-lab-implement-prerequisites.ps1](../ozo-lab-implement-prerequisites.ps1): the script, with comment-based help and `PSScriptInfo`.
- Sibling repos (all in `~/Git/Orchestrator/`): OZO-Lab (the release this script downloads), OZO-Lab-Customize-ISOs (the next step after `-Customization`), OZO-Lab-Create-VMs (the next step after `-Installation`).
- Lab notes shared across projects: `~/Git/Orchestrator/claude/labs/ozo-ad-lab.md` and `ozo-linux-lab.md`.
- OZO Lab global project, decisions and release order: `~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`; phase 1 review findings: `REWORK-PHASE1-REVIEW.md` in the same folder.

## Contributors

Agents who have worked on this project, with their role. Each handoff adds
anyone new. Commela builds the credits in the repo's root README from this
list, so keep it accurate and don't remove past contributors.

- Claude (consultant): onboarding setup and coordination; releases, Gallery verification
- Pshelly: PowerShell expert; onboarding plan; code review and merge design; merged script and Pester suite (2026-12-05); missing Mount, D19 (2026-12-07); operator access, Linux ISOs, missing-ISO warnings and tests (to 2026-12-10); release pin test (2026-12-13); 1.0.1 switch to the shared OZO and OZOFiles functions, D31, and the link check above -LabPath (2026-12-16); 1.0.2 v2.1.0 pin and the 5.1 Expand-Archive Confirm fix, D32, with its tests (2026-12-19); 1.0.3 exit-0 fix and its tests (2026-12-19); licence tests for .NOTES, LICENSE and README (2026-12-25)
- PaulBlart: security review (M1 ADK check, L1-L5); D12 confirmation and re-check, M-new, R1 (2026-12-05); operator access design, D20 (2026-12-07); D26 race, permissions of moved files (2026-12-10); 1.0.1 security review, L1 link above -LabPath (2026-12-16)
- PaulBlart, Claude (consultant) (2026-12-26): the member threat model, [THREAT-MODEL.md](THREAT-MODEL.md), drafted with the code open, checked against the code and agreed with the human
- Commela (2026-12-26): `SECURITY.md` matched to the threat model; decision record corrections
- Linny: Hyper-V host networking and address-plan review (2026-12-05)
- Dinny: operator-experience review of the prerequisites flow; -Member design (2026-12-05)
- Commela: documentation and comment review; README, CHANGELOG, help and comments for 1.0.0 (2026-12-05); second pass, after the rework (2026-12-10); 1.0.1 CHANGELOG, README and message review (2026-12-16); 1.0.2 CHANGELOG and D32 wording (2026-12-19); 1.0.3 CHANGELOG, README, comments and D33 wording (2026-12-19)
- Contesta: test audit and independent runs; suite audit with mutation proofs, green and sound (2026-12-05, 2026-12-10, 2026-12-13 twice at release, 2026-12-16, 2026-12-19 twice for 1.0.2, 2026-12-19 for 1.0.3 with mutants M1-M9; 2026-12-25 twice for 1.0.4, ILP104-*)
- Lawra: licensing, Microsoft media and ADK terms review; licence and terms wording, SECURITY.md (2026-12-05)
