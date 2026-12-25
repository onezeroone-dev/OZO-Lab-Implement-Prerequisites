# Status

Last handoff: 2026-12-25

**Released: v1.0.4** (2026-12-25, PR #5, https://github.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites/releases/tag/v1.0.4; **not yet on the Gallery**: the human publishes, then the consultant verifies the nupkg): `-LabReleaseUri`/
`-LabReleaseCommit` default to OZO-Lab **v2.1.1**
(`a3c9e77aa3532a792abcd0755fafd15abe585051`, checked against the tag and
`git ls-remote`; its DC installs OZOFiles 1.4.0), user agent
`ozo-lab-implement-prerequisites/1.0.4`, and **GPL-3.0-only** (LICENSE,
`.COPYRIGHT`, `.NOTES`, README). **Contesta's official run: green and sound**
(2026-12-25, after Pshelly closed her licence-test finding): 506 passed,
2 skipped (RQ4 on 5.1, by design) on pwsh 7.6.11 and 5.1, also
`-NonInteractive`; PSSA 0; every pin, version and licence mutant killed
(LOG.md). The 1.0.4 default download path is not yet run for real.

**Released: v1.0.3** (2026-12-19, PR #4, https://github.com/onezeroone-dev/OZO-Lab-Implement-Prerequisites/releases/tag/v1.0.3): the exit-0 fix. An exception escaping the runner (`::new()` or `Run()`, e.g. the logger's `Write` throwing) made a `-File` run exit 0; `# MAIN` is now a `Try`/`Catch` that writes any results, sets exit 1 and rethrows (D33; the human chose exit 1 even when only the final log write fails). **On the PowerShell Gallery, signed and verified** 2026-12-19: the human published with OZO-Publish-PowerShell 2.1.1 (its first live run); `-VerifyOnly` "Verified" (exit 0), and the consultant's nupkg check passed (id and version 1.0.3, dependencies OZO 1.10.0, OZOFiles 1.3.0, OZOLogger 1.2.1, signature Valid and timestamped, signed file = `git archive` of `v1.0.3` + CRLF + signature block). **Contesta's audit: green and sound**; final run 504 passed, 2 skipped (RQ4 on 5.1) on 7.6.11 and 5.1, also `-NonInteractive`; PSSA 0; every mutant killed after Pshelly's follow-up tests (LOG.md). Commela reviewed the wording.

Before it: v1.0.2 (2026-12-19, OZO-Lab v2.1.0 default and the 5.1 Confirm fix, D32), v1.0.1 (2026-12-18), 1.0.0. All signed and verified on the Gallery. The Live set has never run.

Part of the OZO Lab rework (decisions and release order:
`~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`; cross-repo
next steps: that folder's `STATUS.md`).

## Blocker

None.

## Next steps

1. **Publish 1.0.4** (released on GitHub 2026-12-25): the human publishes with OZO-Publish-PowerShell 2.0.0
   or later and the consultant verifies the nupkg (signature, version,
   dependencies) as for 1.0.3 (LOG.md). Contesta's run is done. Optional
   later: a `-Customization` run that downloads v2.1.1 by default.
2. **Optional, Pshelly (Contesta's note, 2026-12-19):** an AST test that the
   script never sets `$global:ConfirmPreference` (today only the breakage
   it would cause catches it).
3. **The elevated Live run** (`Tests\Live`; the human): ownership at
   creation, `Set-Acl` propagation to existing children,
   `icacls /remove:g … /T`, the ADK check through
   `Test-OZOMicrosoftSignature` against real installers. If `:72` passes,
   Pshelly drops `CurrentUserSid` from the `NewSecureDirectory` post-check.
4. **`-Installation`** for real, and the `-Member` prompt for a standard
   domain user elevating with domain-admin credentials on the lab client.
5. **Optional, low (Pshelly):** NoPropagateInherit in `TestGrant` is
   untested: non-admin operator, NoPropagateInherit variants of the
   inherit-only Modify entry (expect Changed) and the 0x116 entry (expect
   Satisfied, no `Set-Acl`).
6. **D32 Revisit:** `Expand-Archive` can still ask once, for the zip, if the
   global `$ConfirmPreference` is Medium or Low; replacing it with
   `ZipFile::ExtractToDirectory` would end that (needs a path-traversal
   test).

## Done but unverified

- `Save-OZODownload` has run only under mocks here; the 2026-12-19 public
  rebuild ran 1.0.1's `-Customization` for real (it worked, with the Confirm
  prompts).
- The Live set has never run.
- 1.0.3's error path (exit 1 after an escaped exception) has run only in test children with a fake logger, never on a real host.

## Open questions

None.
