# Security review: 1.0.1, shared OZO and OZOFiles functions (consolidation plan 1, Phase 2)

- **Reviewer:** PaulBlart, 2026-12-16
- **Scope:** `development` at 22331d5 (D31). How the script calls `Save-OZODownload`,
  `Get-OZODesktopUserSid`, `Get-OZOUserDownloadsPath`, `Resolve-OZOAccountName`,
  `New-OZODirectoryWithSecurity`, `New-OZOAdminOnlyDirectorySecurity`,
  `Test-OZOAdminOnlyAcl`, `Test-OZOMicrosoftSignature` and `Get-OZOPendingReboot`.
  The functions themselves were reviewed in the OZO and OZOFiles repos
  (`agents-documentation/plans/security-review-consolidation*.md` there) and
  aren't re-reviewed here.
- **Read in full:** the diff of 22331d5 (script and CHANGELOG), D28 to D31,
  STATUS.md; in the script, `StepAdk`, `TestAdkInstaller`, `StepLabResources`
  (both branches), `NewLabMount`, `FindDownloads`, `StepCustomISOs` (start),
  the LocalGroup desktop-account branch, `NewSecureDirectory`,
  `GetTempDirectory`, `SaveOperatorCopy`, `InvokeDownload`, the ISO download
  loop. In the modules: `Get-OZODesktopUserSid`, `Get-OZOUserDownloadsPath`
  (link checks), `Test-OZOMicrosoftSignature`, `New-OZODirectoryWithSecurity`
  and its private helpers (`Find-OZOFilesPathReparsePoint`,
  `Test-OZOFilesCreatedDirectory`).
- **Sampled:** the unit tests for rule L4 and the ADK download
  (`Tests/Unit/Prerequisites.Tests.ps1:693`, `:780`, `:1663`).
- **Not done:** I didn't re-run the suite or PSScriptAnalyzer (Pshelly's
  run: 485/485, PSSA 0; Contesta's audit is pending). Nothing ran against a
  real junction, mounted folder or ADK installer; that's the Live set.

## Verdict

No critical, high or medium findings. The switch to the module functions
keeps every control 1.0.0 had and tightens three of them (signer names read
from the encoded certificate, an unreadable signature refused, links above a
new folder refused and re-checked after creation). Rule L4 holds: every
download goes to the admin-only temporary folder or `<LabPath>\ISO`, and a
unit test pins it (`Prerequisites.Tests.ps1:1663`).

## Findings

### L1 (low): a link above `-LabPath` is refused with the wrong advice, after the download

- **Where:** `ozo-lab-implement-prerequisites.ps1:1064` (staging creation)
  and the catch at `:1109`; also `NewLabMount` (`:1162`) with the catch at
  `:1021`.
- **What:** when `New-OZODirectoryWithSecurity` refuses a junction, symbolic
  link or mounted folder above the new staging folder, the error lands in
  the release step's catch, which says "Check your internet connection and
  run this script again". It also happens only after the release has been
  downloaded and expanded. For `Mount` in an existing lab folder, the advice
  is to remove the lab folder.
- **Why it matters:** not exploitable; the control works. But wrong advice
  on a security refusal invites the operator to work around it (run again,
  move things by hand, or decide the check is flaky), and a refusal they
  don't understand is friction we added.
- **Fix direction (Pshelly):** before downloading, check the nearest existing
  parent of the lab folder and its ancestors for reparse points
  (`Get-OZOReparsePoint -Ancestors` from OZOFiles) and fail the step with a
  message that names the link and suggests a path on a drive letter. Keep
  the module's check at creation as the guard against a race. Optionally
  recognise the `OZOFilesParentIsLink` / `OZOFilesDirectoryLinked` error IDs
  in both catches and give the same advice.
- **Test:** a `-LabPath` whose parent is a junction (or a mocked
  `Get-OZOReparsePoint` that reports one) fails `LabResources` with a message
  naming the link, and `Save-OZODownload` is never called. It fails on
  22331d5.

### I1 (informational): one CHANGELOG line says the opposite of the code

- **Where:** `CHANGELOG.md`, 1.0.1, "a process whose owner can't be read is
  ignored".
- **What:** `Get-OZODesktopUserSid` (OZO `OZO.psm1:230`) returns no SID at
  all when any File Explorer's owner can't be read: the desktop account
  becomes unknown, which is the safe behaviour (it never guesses, so it never
  offers or silently picks the wrong account at `:713-715`). "Ignored" reads
  as if the other processes' owners would still be used.
- **Fix direction (Pshelly, Commela):** reword, e.g. "a File Explorer that
  isn't Windows' own is ignored; if any owner can't be read, the desktop
  account is treated as unknown", or drop the line if nothing changed for
  operators. Documentation only.

### I2 (informational): parent folders made by `-CreateParents` stay behind after a failed run

- **Where:** `:1064` with the `Finally` at `:1110-1115`.
- **What:** the `Finally` removes the staging folder but not the admin-only
  parent folders created for it. They're empty and admin-only, so there's no
  exposure; only clutter. No change needed unless Pshelly wants it.

### I3 (informational): the signer refusal logs certificate names

- **Where:** `:867`, via `Test-OZOMicrosoftSignature`'s reason.
- **What:** the subject and issuer text come from the downloaded file. They
  reach the log only when the chain is already trusted (status Valid), so an
  attacker would need a publicly trusted code-signing certificate to write
  arbitrary text there. No action.

## Answers to Pshelly's questions

1. **Linked or uncheckable *Downloads* folder: warn, or fail the step?**
   Recommendation: **keep the warning with the step Satisfied** (as 1.0.0,
   D28). The risk was the elevated session following a link in another
   account's profile to a share (NetNTLM leak) or a system folder; the
   script already refuses to look inside, which is the whole control.
   Failing the step adds no protection: the step never reads the ISOs, and
   OZO-Lab-Create-VMs checks them itself when it uses them. It would only
   block an operator whose profile has a redirected *Downloads* (OneDrive or
   folder redirection), which is common and benign. The summary already says
   the ISOs weren't checked (`CustomISOsUnchecked`), and the warning names
   the folder and `-CustomISOPaths`. The human decides; this is an
   operator-visible change either way.
2. **Issuer in the refusal; unreadable signature now a refusal.** Both
   acceptable, and the second is an improvement: an unreadable signature is
   failing closed (CWE-636 avoided), and the step was already Failed, so
   only the wording changes. Naming the issuer helps the operator tell a
   wrong file (the Driver Kit, a proxy page) from a tampered one.
3. **`-CreateParents` making new parents admin-only.** Acceptable, and the
   safer choice. The alternative, inheriting from the existing parent, gives
   a folder under `C:\` the inherited "Authenticated Users: Modify" entry,
   so another local account could change the lab's path. Two consequences
   worth a README line (Commela): a standard operator can't list those
   parent folders in File Explorer, though they can still open the lab
   folder by its full path (Windows grants Bypass traverse checking to
   Everyone by default); and they're left behind after a failed run (I2).
   An existing parent is still trusted as it is; see "Outside the scope".
4. **Refusing a `-LabPath` on a volume mounted into a folder.** The right
   trade-off. A mounted folder and a junction share one reparse tag
   (`IO_REPARSE_TAG_MOUNT_POINT`); telling them apart means reading the
   reparse data and accepting only a `\??\Volume{GUID}\` target, which is
   more parsing code in a security check, for a setup that a drive letter
   avoids. If the human wants mounted folders supported, that belongs in
   OZOFiles (`New-OZODirectoryWithSecurity`), not in this script; creating a
   mounted folder needs an administrator, so the risk of that exception
   would be low. Either way, fix the message (L1).

## Outside the scope

- **Pre-existing, low:** `New-OZODirectoryWithSecurity` checks an existing
  parent only for links, not for who owns it or can delete in it. If the
  operator chooses a `-LabPath` under a folder another local account
  created (for example `C:\Labs`, created by a standard user, since
  Authenticated Users may create folders in `C:\`), that account can later
  rename the lab folder away and put its own in its place. This script's
  next run refuses a lab folder not owned by Administrators (`TestLabAcl`),
  but OZO-Lab-Customize-ISOs reads `Builds` from that path elevated. The
  default `C:\ozo-lab` isn't affected. Likelihood is low (a second local
  account, a predicted path, a non-default `-LabPath`); a warning when the
  nearest existing parent isn't owned by Administrators or SYSTEM, or
  grants delete-child to others, would be a light fix. Worth a look by
  Pshelly and whoever owns OZO-Lab-Customize-ISOs' lab-folder check; not
  blocking 1.0.1.
