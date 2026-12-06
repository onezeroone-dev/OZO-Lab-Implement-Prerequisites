# Status

Last handoff: 2026-12-05

Part of the OZO Lab rework (decisions and release order:
`~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`). This repo
holds `ozo-lab-implement-prerequisites.ps1` **1.0.0**. It replaces both
earlier prerequisites scripts, with mutually exclusive `-Customization` and
`-Installation` modes (D2-D5).

Built and reviewed on 2026-12-05:
- the restart flow (D6);
- the Hyper-V Administrators default with `-Member` and desktop-account
  detection (D7, D14);
- the checked ADK download (D8);
- Windows Server host support, untested (D10);
- the secure temporary folder and owner-anchored lab folder (D12);
- the pinned OZO-Lab release `v2.0.0` and release commit (D13);
- hashed ISO downloads, and hashing of existing ISOs.

**Tests:** `pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1`, and the same
with `powershell.exe -NoProfile -ExecutionPolicy Bypass -File`. 291/291,
exit 0, on 7, 5.1 and 7 with `-NonInteractive` (2026-12-05). PSSA
(`Invoke-ScriptAnalyzer -Path . -Recurse -Settings .\PSScriptAnalyzerSettings.psd1`)
gives 0 findings. Contesta hasn't audited the suite yet.

## Blocker

None. By design, every real `-Customization` run fails at LabResources until
the release commit is filled in (step 5).

## Next steps

1. **Commela:** README (in D5's two-role style: each role can start at its
   own part), CHANGELOG 1.0.0 ("replaces ozo-ad-lab-implement-customization-prerequisites
   and -installation-prerequisites"), help prose and Acknowledgements. Cover:
   - a "Restarts" section: exit codes 0, 3010 and 1, and the printed rerun
     command;
   - the Hyper-V Administrators risk. Start from Dinny's revised wording in
     the global OVERVIEW.md, under the L5 decision, plus PaulBlart's tweak
     after "asks whether to add your everyday account instead": "(answer N
     if you keep a separate administrator account on purpose)";
   - `-Member` / `-Account`: the prompt's outcomes (Y, N, `-WhatIf`,
     `-NonInteractive`), the account rules (D14: don't pass a group), Entra
     accounts expected to work but untested, and the removal command;
   - Windows Server hosts: supported, untested, reports welcome;
   - `-NonInteractive`: no prompts, the elevated account is added, no
     restart is offered;
   - ADK: it's installed silently, which means accepting Microsoft's terms;
     the script checks the signature and product name;
   - `C:\ozo-lab`: admin-only, and the owner rule (D12);
   - `-WinAdkPath` and `-LabZipPath` default to a secure temp folder;
   - `-LabReleaseCommit` and the hashing of existing ISOs, about a minute
     per run.
2. **Lawra:** `.COPYRIGHT` and `.NOTES` wording, ADK and Microsoft
   evaluation-media terms, SECURITY.md.
3. **PaulBlart** (read-only, can run alongside step 1): confirm the L2
   design in D12. It's an owner anchor plus an admin-only ACL instead of
   refusing on any child; an elevated user owns what they create.
4. **Contesta:** audit and official run, including under `-NonInteractive`.
5. **At release:** after the OZO-Lab `v2.0.0` tag exists, replace the
   `SET-AT-RELEASE` default of `-LabReleaseCommit` (`# RELEASE STEP:`
   comment, near `:135`) with `git rev-parse v2.0.0^{commit}`. Update its
   assertion in `Tests/Unit/Script.Tests.ps1` and rerun.
6. **Rebuild day:**
   - check the evaluation ISO SHA-256 pins against fresh downloads (they
     were computed from local copies);
   - run `Tests\Live` elevated once;
   - do a real run on `ZA-XPS-8940`, which has OZO 1.8.0;
   - on the lab client, a standard domain user elevating with domain-admin
     credentials should see the `-Member` prompt.

## Done but unverified

- Nothing has run for real:
  - the elevated `Set-Acl` and per-file `SetOwner`;
  - a real ADK install through the check;
  - real switch, address and NAT creation;
  - the Server path (no Server host);
  - Entra and Microsoft-account lookups (no tenant).

## Open questions

- None for the human.
