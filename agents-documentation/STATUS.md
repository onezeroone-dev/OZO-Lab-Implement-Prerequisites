# Status

Last handoff: 2026-12-05

Part of the OZO Lab rework (decisions and release order:
`~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`). This repo
replaces both earlier prerequisites scripts with one,
`ozo-lab-implement-prerequisites.ps1`, which takes mutually exclusive
`-Customization` and `-Installation` switches (D2-D5).

On 2026-12-05 Pshelly built the merged script and its Pester suite:
- her restart flow (D6);
- the checked ADK download (D8);
- secure temporary and lab folders;
- tag-pinned release download;
- hashed ISO downloads;
- the Hyper-V Administrators warning and removal command (D7).

The old customization script is deleted. The suite passes; nothing has run
for real.

**Tests:** `pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1` and
`powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1`.
Both gave 201/201, exit 0, on 2026-12-05 (Pshelly, rerun by the consultant).
PSScriptAnalyzer: 0 findings. Contesta hasn't audited the suite yet.

## Blocker

None.

## Next steps

1. **Pshelly:**
   - confirm the version is **1.0.0** (D11) and pin `LabReleaseUri`
     (`ozo-lab-implement-prerequisites.ps1:124`, now the placeholder `v1.1.0`)
     to `.../releases/tags/v2.0.0`;
   - update the matching default assertion in `Tests\Unit\Script.Tests.ps1`;
   - rerun the suite on both editions.
2. **Pshelly builds two agreed designs, with tests:**
   - the `-Member` parameter, plus desktop-account detection and a prompt
     ([DECISIONS.md](DECISIONS.md) D7, design agreed with Dinny);
   - Windows Server host support through `Install-WindowsFeature`, with a
     clear failure when no Hyper-V feature is found (D10; untested, and the
     docs say so). Linny verified that `Microsoft-Hyper-V-All` returns
     `$null` on Server 2025.
3. **Step 4:** Commela, then Lawra, then Contesta.
   - Commela writes the README with:
     - a "Restarts" section (exit codes 0/3010/1, the rerun command);
     - the Hyper-V Administrators risk, starting from PaulBlart's wording in
       the global OVERVIEW.md, L5 decision;
     - ADK terms, the admin-only `C:\ozo-lab`, and the temporary-folder
       defaults of `-WinAdkPath` and `-LabZipPath`;
     - D5's two-role wording.
   - Commela also writes the CHANGELOG ("replaces …") and updates the help
     prose.
   - Lawra checks `.COPYRIGHT`, `.NOTES` and the ADK terms.
   - Contesta audits and runs the suite.
4. **Before release:**
   - Check the two evaluation ISO SHA-256 pins against a fresh download on
     rebuild day. They were computed from local copies; the client hash starts
     `755A90D4` and the server hash starts `D0EF4502`.
   - Run the elevated live set (`Tests\Live`) once.
5. Real run on `ZA-XPS-8940` as part of the AD lab rebuild from scratch.
   ZA-XPS-8940 now has OZO 1.8.0.

## Done but unverified

None of these has run for real:
- the elevated `Set-Acl` with owner Administrators;
- a real ADK install through the new check;
- real switch, address and NAT creation.

`Tests\Live\Live.Tests.ps1` (opt-in, elevated) covers the ACL and the
signature check on real installers. Pshelly's downloaded test installers are
in a session scratchpad, so expect them to be gone.

## Open questions

- None for the human. D7's account parameter is delegated to the consultant
  and Dinny.
