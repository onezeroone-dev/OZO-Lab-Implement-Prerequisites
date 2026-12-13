# Sources

| Source | Accessed | What it established | Status |
|---|---|---|---|
| [../README.md](../README.md), [../CHANGELOG.md](../CHANGELOG.md), [../LICENSE](../LICENSE) | 2026-12-04 | Purpose, parameters, version history (1.1.0), GPL-2.0 licence; README default for `OZOADLabZipPath` disagrees with the code | Current |
| `ozo-ad-lab-implement-customization-prerequisites.ps1` (this repo's script before the merge; in git history) | 2026-12-04 | Full behaviour; basis of every finding in KNOWLEDGE.md | Current |
| `~/Git/Orchestrator/OZO-AD-Lab-Implement-Installation-Prerequisites/ozo-ad-lab-implement-installation-prerequisites.ps1` | 2026-12-04 | Shows the duplicated methods | Current |
| `~/Git/Orchestrator/claude/labs/ozo-ad-lab.md` | 2026-12-04 | Finished lab's shape (switch, IPs) | Current |
| [OZO AD Lab Part II: Customization Prerequisites](https://onezeroone.dev/active-directory-lab-part-ii-customization-prerequisites/) | not yet read | The manual steps this script automates; read in M1 | To read |
| PSScriptAnalyzer 1.25.0 run (default rules) | 2026-12-04 | Baseline: 3 Information findings, nothing at Warning or Error | Current |
- **Active Directory Lab write-up, 8 posts** (https://onezeroone.dev/active-directory-lab-part-i-introduction/ onwards; read 2026-12-05). Posts 3 and 5 document the customization and installation prerequisites this script automates. The consultant keeps updated drafts of the posts: `~/Git/Orchestrator/claude/global-projects/ozo-lab/writeup-drafts/README.md`.
- **Windows ADK licence terms** (installed copy, `C:\Program Files (x86)\Windows Kits\10\Assessment and Deployment Kit\Docs\Eula\en-us\eula.rtf`; read by Lawra 2026-12-05). They forbid sharing, publishing or distributing the ADK; only code marked "sample" is distributable. The ADK download page on Microsoft Learn (updated 2026-10-28) shows no terms.
- **Windows Server 2025 Retail licence terms** (microsoft.com, dated 2024-10-30; read by Lawra 2026-12-05). 2(h) forbids publishing, lending, copying or transferring except as permitted, and evaluation use in production or after the period. Basis of the same-organisation hand-over wording. The EULA inside the evaluation ISO itself wasn't read.
- **GitHub private vulnerability reporting** (REST API `/repos/onezeroone-dev/OZO-Lab-Implement-Prerequisites/private-vulnerability-reporting`; checked 2026-12-05): `enabled: True` after the human turned it on.
