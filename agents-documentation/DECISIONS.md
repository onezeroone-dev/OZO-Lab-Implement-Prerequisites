# Decisions

Append-only. Newest at the bottom. To change a decision, add a new entry that
supersedes the old one, and note that in the old entry.

## D1: Work on branch development for onboarding (2026-12-04)

- **Decision:** Onboarding work (agent documentation, the onboarding plan, and the follow-up review, documentation and test work) happens on the `development` branch.
- **Alternatives:** A dedicated onboarding branch; working on `main`.
- **Why:** Decided by the human 2026-12-04. The human squash-merges feature branches into `main`.
- **Revisit if:** The human asks for separate branches per milestone.

## D2: Merge the two prerequisites scripts into this repo (2026-12-05)

- **Decision:** `OZO-AD-Lab-Implement-Customization-Prerequisites` and `OZO-AD-Lab-Implement-Installation-Prerequisites` are replaced by this repo, publishing `ozo-lab-implement-prerequisites`, with mutually exclusive switches `-Customization` and `-Installation`. History seeded from the customization repo.
- **Alternatives:** keep two repos; the switch names `-Prerequisites` / `-Installation` (the human's first wording).
- **Why:** Decided by the human: one codebase. The customization script was already a superset of the installation one. `-Customization` was chosen over `-Prerequisites` because it names the set of steps and matches the write-up's Part II title.
- **Revisit if:** the two modes stop sharing steps.

## D3: Shared names become "OZO Lab"; existing legacy objects keep working (2026-12-05)

- **Decision:** Default switch and NAT `OZO Lab NAT`, extract folder `C:\ozo-lab`, release from `OZO-Lab` (the renamed `OZO-AD-Lab`). An existing `OZO AD Lab NAT` is found and used. AD-only names keep "AD" (`OZO-AD-Lab-*.iso`). The rule when both switches exist is still open (STATUS.md).
- **Why:** Decided by the human, so the names fit an operator of either lab or both, without migrating existing hosts.

## D4: Old Gallery scripts frozen, not shimmed (2026-12-05)

- **Decision:** The two old scripts stay on the Gallery unchanged; their repos get deprecation notices and are archived, never deleted or renamed. The human accepted that the old customization script breaks once `OZO-AD-Lab` is renamed: it finds the extracted zipball with `-Like "onezeroone-dev-OZO-AD-Lab*"`, and GitHub names that folder after the current repo name.
- **Alternatives:** a final version of each old script that warns and calls the new one (the consultant's recommendation).
- **Revisit if:** Gallery users of the old customization script report the breakage.

## D5: Two roles, possibly on two machines (2026-12-05)

- **Decision:** Customization and installation may be done by different people on different hosts: one builds the custom ISOs once and stores them; any number of others start at installation. So the modes stay separate, each mode's help, messages and links must stand alone for its role, and the installation mode's "custom ISOs present" step is the hand-over check.
- **Why:** Stated by the human, explaining why the write-up repeats steps that Dinny's review called redundant.

## D6: Restart flow: no auto-resume, a Y/N prompt, exit codes 0/3010/1 (2026-12-05)

- **Decision:** The feature is judged by `.State` only (`RestartRequired` reads `Possible` while Hyper-V is enabled, verified by the human on `ZA-XPS-8940`). A pending restart skips the network step, offers a restart through `Get-OZOYesNo` (never under `-WhatIf`) and prints the exact rerun command. Exit codes: 0 all satisfied, 3010 restart needed, 1 any failure. The network step also requires `HypervisorPresent` and `vmms` Running (Linny). CBS and Windows Update pending-restart keys only warn.
- **Alternatives:** auto-resume after restart (RunOnce or a logon task); a restart-without-asking switch.
- **Why:** Pshelly's design, adopted by the human: auto-resume persists elevated code at logon and the risks are too great.
- **Revisit if:** the human asks for an opt-in `-ResumeAfterRestart` (design sketch in the phase 1 review).

## D7: Hyper-V Administrators membership stays the default (2026-12-05)

- **Decision:** The script keeps adding the operator's account to Hyper-V Administrators. It warns when the account isn't a direct member of local Administrators (or says it can't tell) and prints `Remove-LocalGroupMember -SID S-1-5-32-578 -Member '<account>'` in the summary. Commela documents the risk with PaulBlart's wording (global OVERVIEW.md).
- **Why:** The human's least-privilege reasoning: operators shouldn't need the admin token for day-to-day lab work. PaulBlart agreed it's acceptable (L5 stays Low).
- **Standard users (decided 2026-12-05 by Dinny and the consultant; the human delegated it):** because the script runs elevated, a standard user who elevates with separate admin credentials used to get the *admin* account added. Fix:
  - a new `-Member` parameter (alias `Account`); unbound means the current account, so an admin elevating their own token sees no change;
  - the account is resolved through LSA to a SID before any step runs; only `S-1-5-21-` and `S-1-12-1-` SIDs are allowed, and Domain Users (513) and Domain Computers (515) are rejected;
  - when `-Member` is unbound and the desktop session's `explorer.exe` owner differs from the elevated account, a `Get-OZOYesNo` prompt offers the desktop account (Y) or the elevated account (N, the old default). Under `-WhatIf` there's no prompt, and the output names the command to rerun.

  Every message names the target account. The admin-membership check is skipped for the elevated current account; this fixes a false "can't determine" on domain-joined hosts. Alternatives: the parameter alone (operators who need it won't read the help first); detection alone (no `-WhatIf`, helpdesk or scripted use). Entra accounts are expected to work but untested (no tenant). Pshelly builds it.

## D8: ADK from linkid 2289980, checked before it runs (2026-12-05)

- **Decision:** The default ADK link is `linkid=2289980`. Before running it, the script requires signature Valid, a Microsoft signer and issuer, and ProductName starting "Windows Assessment and Deployment Kit". The install waits at most 30 minutes; exit codes 0 and 3010 count as success.
- **Why:** PaulBlart M1: the old link 2128854 now serves the WDK (verified 2026-12-05).
- **Revisit if:** Microsoft moves the ADK again; the product check will fail safely.

## D9: Version 2.0.0, requiring OZO 1.8.0 (2026-12-05)

- **Decision:** The first release of `ozo-lab-implement-prerequisites` is 2.0.0, superseding the earlier "start at 1.0.0" decision. It pins the OZO-Lab release `v2.0.0` and requires OZO 1.8.0, which the human published on 2026-12-05.
- **Why:** Decided by the human: a major version signals to 1.x operators that they may need to start from the beginning.

## D10: Windows Server hosts supported, untested (2026-12-05)

- **Decision:** On Server editions (`ProductType` other than 1), the script installs Hyper-V with `Install-WindowsFeature Hyper-V -IncludeManagementTools` and reads `Get-WindowsFeature` states. Client editions keep the DISM path. A feature that can't be found fails clearly on either path. The docs say Server hosts are untested and reports are welcome.
- **Alternatives:** Windows 10/11 hosts only, with a clear failure on Server (the consultant's lean).
- **Why:** Decided by the human. Linny verified on Server 2025 that `Microsoft-Hyper-V-All` doesn't exist there (the lookup returns `$null` with no error), so the old approach could never work on Server.
- **Revisit if:** someone reports a Server run, or a Server host becomes available for testing.

## D11: Version 1.0.0, superseding D9 (2026-12-05)

- **Decision:** The first release is 1.0.0. It still pins the OZO-Lab release `v2.0.0` and requires OZO 1.8.0.
- **Why:** The human's final version plan (global OVERVIEW.md, "Versions, final"): only the OZO-Lab release takes v2.0.0, as the signal for the whole lab; new software starts at 1.0.0 and updated software gets a minor bump.

## D12: Trusting an existing C:\ozo-lab: owner anchor plus admin-only ACL (2026-12-05)

- **Decision:**
  - The staged release copy is given Administrators as owner throughout before it's moved into place.
  - An existing lab folder is trusted only if its root is owned by Administrators or SYSTEM.
  - If the root's ACL isn't admin-only, every item is checked, and the script refuses on any other owner before tightening the ACL.
  - If the root is Administrators-owned and the ACL is admin-only, the tree is trusted without walking it, because only administrators could have written into it.
- **Alternatives:** refuse on any child not owned by Administrators or SYSTEM. Rejected, because Pshelly verified that a folder created elevated is owned by the user's own SID (`C:\ozo-ad-lab` is owned by `ZA-XPS-8940\aliev`), so normal reruns and Customize-ISOs output would always fail.
- **Why:** PaulBlart L2 (Low): a standard user could pre-create `C:\ozo-lab` with subfolders they own, which then feed the ISOs and the DISM mount. PaulBlart reviews the design in step 4.
- **Revisit if:** the elevated per-file `SetOwner` fails on a real tree (untested; mocked).
- **Amended (the human, 2026-12-05, after PaulBlart's step 4 check):** if an existing root isn't admin-only, the script refuses and asks the operator to remove the folder, instead of walking the tree and tightening the ACL. That's PaulBlart's option 1. It closes the gap between the walk and `Set-Acl`, and the case where a user edited an admin-owned file in place. The script never makes a loose admin-owned root itself, so this only affects folders someone else made. PaulBlart's other findings go to Pshelly with it: (A, required) the move from staging to `$LabPath` must fail if `$LabPath` appeared during the download, because `Move-Item` nests inside an existing folder; (C) refuse reparse points; (D) create the staging folder with its ACL in one step; (F) a `Tests/Live` test of `SetAdministratorsOwner`, a real user-owned child and a junction. Not yet built.
- **Note (PaulBlart, 2026-12-10): a child's owner isn't checked, on purpose.** Only the root's owner is; an item inside owned by a non-admin is accepted, and D12 covers that. Informational, because a standard user can't become an owner without an administrator giving them ownership. A test pins it. Optional hardening: check the owner of `Builds`, its four folders, `ISO`, `WIM`, `WIM`'s direct subfolders and `Mount`. **Decision (the human, 2026-12-10): no; D12 covers it.**

## D13: Pinned release commit, filled in at release (2026-12-05)

- **Decision:** `-LabReleaseCommit` (Customization set) defaults to the placeholder `SET-AT-RELEASE`. A real `-Customization` run fails loudly until the release step replaces it with `git rev-parse v2.0.0^{commit}`, and updates the default assertion in `Tests/Unit/Script.Tests.ps1`. The extracted folder's commit must match, or LabResources fails.
- **Why:** PaulBlart L3: tags can move, and GitHub doesn't guarantee zipballs are byte-stable, so the commit is the anchor. The human also turned on immutable releases for OZO-Lab (OZO-Lab D8).

## D14: Account types for -Member: a known gap (2026-12-05)

- **Decision:** Besides the `S-1-5-21-`/`S-1-12-1-` prefixes and RIDs 513 and 515, the script refuses RIDs 501 (Guest) and 514 (Domain Guests), and local groups. Domain and Entra groups can't be detected without a directory bind, so they aren't refused. The help says exactly that and tells operators not to pass a group.
- **Why:** PaulBlart's D7 Low. .NET gives no LSA `SID_NAME_USE`. The operator is an elevated admin, so this guards against mistakes, not attacks.
- **Revisit if:** a cheap, reliable account-type check turns up.

## D15: Paths the operator passes are never used in place (2026-12-05)

- **Decision:** `-WinAdkPath` and `-LabZipPath` keep working, but the script always downloads, verifies, runs and expands inside its admin-only temp folder. If the operator gave a path, the file is copied there afterwards for them to keep and is never read back.
- **Alternatives:** refuse a path whose folder isn't admin-only (simpler, but a run that worked before could stop); accept the risk and document it.
- **Why:** PaulBlart's step 4 re-check found M-new (Medium, CWE-367/CWE-59): with a path in a folder ordinary users can change, such as `C:\` or an admin-made `C:\Temp`, a standard user could swap `adksetup.exe` between the signature check and its elevated run, or swap the release zip before it's expanded into `C:\ozo-lab`. It's older than this rework and separate from L2. Working in temp and copying out closes it while keeping the parameters and where the file ends up, so callers keep working.
- **Status:** assigned to Pshelly, with a test that fails on the current code.

## D16: R1 accepted, a narrow race in the lab-folder checks (2026-12-05)

- **Decision:** The human accepts R1 (Low). No fix.
- **Risk:** a standard user who pre-creates `C:\ozo-lab` could swap it for a junction between the reparse-point check and the owner and ACL checks, then swap it back. That takes two swaps in a window of milliseconds, a suitable admin-owned, admin-only target that may not exist by default, and an attacker who is already a local user.
- **Alternative:** hold one Windows handle (`CreateFile` with `FILE_FLAG_OPEN_REPARSE_POINT`, no delete sharing) across all the checks, through P/Invoke. Rejected: that code would cost more in maintenance and review than the risk is worth for a lab tool.
- **Revisit if:** the script moves to a compiled module, or a simpler way to hold the folder becomes available.

## D17: Help-text tests match key phrases, not whole sentences (2026-12-05)

- **Decision:** The tests that read the help (`Tests/Unit/Script.Tests.ps1`) check the words that carry each promise to operators ("Windows Server" ... "untested", each refused account and RID, "Hyper-V Administrators group ... running the script" in each mode), not whole sentences.
- **Alternatives:** keep exact-sentence tests (they break on harmless rewording, which teaches people to ignore red tests); drop them (the promises would lose their guard).
- **Why:** The human chose the consultant's recommendation after Contesta's audit. Each loosened test still fails when its promise is removed (mutants by Pshelly and Contesta).
- **Revisit if:** a reword that keeps the meaning still breaks a test, or a promise is lost without one failing.

## D18: `.EXTERNALMODULEDEPENDENCIES` is empty (2026-12-05)

- **Decision:** The PSScriptInfo field is empty; `#Requires` alone declares OZO and OZOLogger. A PSScriptInfo test pins both.
- **Why:** Publish-Script leaves out modules listed in that field, so `Install-Script` wouldn't install them for operators. The field is for modules that aren't in the Gallery, and both are (`Find-Module`, 2026-12-05). Found by Pshelly; same fix in Create-VMs (its D20).
- **Revisit if:** the script depends on a module that isn't in the PowerShell Gallery.

## D19: The script creates a missing Mount in an existing lab folder (2026-12-07)

- **Decision:** An existing lab folder that lacks only `Mount` isn't refused. After the folder passes its ownership, permissions and reparse-point checks, the script creates `Mount` inside it with the admin-only ACL, makes Administrators its owner, and reports "created Mount" in the step message (status Changed; Declined under `-WhatIf`). Any other missing item (`Builds\*`, `WIM\*`, `ISO`) still fails the step. The existing folder's own permissions are never changed.
- **Why:** The human's decision, after the build test failed on a hand-filled `C:\ozo-lab`: Git doesn't store empty folders, so a `git archive` or release copy lacks `Mount`. OZO-Lab tracks `ISO/.gitinclude` so `ISO` ships, but `Mount` must stay empty (DISM mounts images there), so it stays out of the repo. Creating it only after the checks means it lands inside a folder already proven admin-only.
- **Scope:** `Mount` only, by the human's choice; not extended to `ISO` or other folders.
- **Revisit if:** another empty folder becomes necessary, or OZO-Lab starts shipping `Mount`.

## D20: The operator can read the lab folder and edit `Builds` (2026-12-07)

- **Decision:** The human's answers to PaulBlart's "(b) plus staging" design; full record in the global OVERVIEW.md, "Operator access to the lab folder". For this repo: the operator is the account `-Member` resolves (the same one added to Hyper-V Administrators). A new lab folder gets Administrators and SYSTEM Full, the operator ReadAndExecute on the whole tree, and the operator Modify inside `Builds\Client` and `Builds\Server` (no DELETE on those two folders, so they can't be deleted or replaced, though one can be turned into a junction in place: see D22; an OWNER RIGHTS ACE limited to Modify). `ISO` and `WIM` stay read-only for the operator; `Mount` is admin-only (the human). An existing strictly admin-only folder is migrated to this layout after it passes the strict check (amends D12 and D19's "never changes an existing folder's permissions"). A rerun with a different operator is refused, naming both accounts. An extra ACE for a local administrator is accepted with a warning; any other extra ACE is refused with the account's name and the exact `icacls "<lab>" /remove:g <SID> /T /C` command.
- **Why:** The build test showed that the admin-only folder can't be opened in unelevated File Explorer, and the customization operator has to edit the answer files and build scripts. PaulBlart rated what remains Low (a split-token operator is the same person; a standard-user operator already has near-admin rights through Hyper-V Administrators).
- **Alternatives:** Modify on the whole folder (elevated writes become redirectable); an elevated editor (Explorer can't practically run elevated); a separate user-editable folder in the profile (same security, more moving parts, wrong profile when elevating with another admin's credentials).
- **Settled 2026-12-07:** Customize-ISOs builds in staging (global OVERVIEW.md, item 1). `WIM` stays read-only for the operator: Windows SIM is meant to run as Administrator (the human).
- **New menu rights (2026-12-07, the human asked after the real-host test):** unelevated File Explorer in `Builds\Client` offered only New > Folder, though Notepad could save and Explorer could delete files. `CreateRights` on each Builds folder itself goes from 0x6 (WriteData, AppendData) to 0x116 (+ WriteExtendedAttributes 0x10, WriteAttributes 0x100). With the inherited read and list, the operator's effective access then covers FILE_GENERIC_WRITE (0x120116). Never DELETE, DeleteSubdirectoriesAndFiles, WRITE_DAC or WRITE_OWNER. `TestLabAcl` needs no change: 0x116 is within `ModifyRights`. Migration: `SetLabLayout`'s `TestGrant(CreateRights)` fails on the earlier layout, so the rights are added and reported as Changed. PaulBlart to review.
- **Corrected 2026-12-26: four folders, not two.** Version 1.0.0 also gave the operator Modify in `Builds\AlmaLinux` and `Builds\Debian` (CHANGELOG 1.0.0), and no entry here recorded it. The list is `BuildFolders` in the script; D23 has the current names of the two Windows folders.
- **Security fixes after PaulBlart's D9/D20 review (2026-12-07; F1 and F3 decided by the human as recommended):** see D21.
- **Built 2026-12-07** (Pshelly, worktree branch `operator-access`, unmerged). Details the design left open, decided while building: (1) an "operator position" is a single user SID (S-1-5-21-/S-1-12-1-, as `-Member` accepts) with ≤ ReadAndExecute on the root or ≤ Modify on `Builds\Client`/`Builds\Server`; any other SID there (e.g. Authenticated Users) is an extra ACE, not an operator. (2) Operator mismatch is checked before the local-admin exception, so a previous operator who is a local admin is still a mismatch. (3) Only explicit Allow ACEs are checked (root must block inheritance; Deny only removes access). (4) The icacls command uses `*<SID>` (icacls needs `*` for a SID). (5) Migration also makes an inherited `Mount` admin-only, but refuses if `Mount` isn't empty (a mounted image could be under it). (6) `TestAdminOnlyAcl` stays strict: it now checks only new folders (`NewSecureDirectory`) and `Mount`; the lab check is `TestLabAcl` with `TestGrant`/`GetRightsMask`, which compare what ACEs grant, not their form. (7) Download progress: `Save-OZOLabDownload` (HttpClient, generic User-Agent, which the GitHub API needs) and `Copy-OZOLabStream` (Write-Progress at most every 500 ms, off under `-NonInteractive`).

## D21: PaulBlart's D9/D20 findings F1, F3 and F5 (2026-12-07)

- **F1 (Medium), decided by the human as recommended:** `SaveOperatorCopy` no longer copies elevated straight to the operator's path (`File.Copy` overwrite followed a planted hard link and could overwrite another file). Chosen: both directions. The destination's folder and every folder above it are refused if any is a reparse point; an existing ordinary file (or hard link) at the path is deleted by name, which never changes the file it led to; the copy is made in the admin-only temp folder under a new name, given a protected ACL (operator = `TargetSid`, Administrators, SYSTEM: Full), and moved with `File.Move`, which fails rather than replace anything that appeared meanwhile. Any failure only warns, as before. Residual (accepted as Low): a parent folder swapped to a junction between the check and the move puts the copy (a fixed, operator-chosen name, Microsoft-signed content) somewhere else; closing that needs handle-based I/O.
- **F3 (Low), the human's choice:** only processes whose `ExecutablePath` is `$Env:SystemRoot\explorer.exe` identify the desktop account; if they belong to different accounts, refuse (Environment fails before any step), naming both. One SID-format check, `TestSidFormat` (`^S-1-[0-9-]+$`), for the owner. Only applies without `-Member`, the only path that looks at the desktop.
- **F5 (Low):** the HttpClient no longer follows redirects itself (`New-OZOLabHttpClient`, `AllowAutoRedirect = $false`); `Save-OZOLabDownload` follows at most 10 by hand and refuses any hop, the first included, that isn't https. Every default URI is https; an operator-given http URI is now refused (the only visible change).
- **Not doing F2** (hard links in Builds; accepted by the human).

## D22: Builds folders' own entries are capped at 0x116; the junction residual is accepted (2026-12-08)

- **Decision (the human, as PaulBlart recommended):** (1) **Contesta's F3:** an existing lab folder where the operator has more than `CreateRights` (0x116) plus read on `Builds\Client` or `Builds\Server` *itself* (for example Modify, with DELETE) is treated as an extra ACE: a warning with the `icacls` command for the default (local admin) operator, a refusal with `icacls "<lab>" /remove:g *<SID> /T /C` for a non-admin operator. `TestLabAcl` splits each Builds entry as `TestGrant` does: the folder-itself part (entries without InheritOnly) must be within `CreateRights -bor ReadRights`, the inherited part within `ModifyRights`; OWNER RIGHTS gets the same split. The refusal text must fit when the extra entry is the operator's own ("has permissions this script doesn't give", not "another account may have changed what's in it"). (2) **PaulBlart's new finding:** with 0x116 alone the operator can empty a Builds folder and turn it into a junction in place (`FSCTL_SET_REPARSE_POINT` succeeded with only FILE_WRITE_ATTRIBUTES, and with only FILE_WRITE_DATA; Verified on the workstation with a hand-built ACL, not the script's own layout). Accepted as **Low**: this script's walk (`:1381-1402`) and Customize-ISOs' checks (its `:406-410`, `:587`, `:641`, `:675`) refuse a junctioned build folder before any elevated write, and Customize-ISOs builds from admin-only staging.
- **Why:** F3's state only arises when an admin edits by hand (no build of this script wrote it), and DELETE on the folder adds only self-denial-of-service, but `TestLabAcl` is the check that enforces the D20 layout and the help's promise should be true. Refusing matches every other extra ACE; migrating silently would rewrite a deliberate admin grant. Dropping WriteAttributes wouldn't stop the junction (WriteData alone was enough) and the New menu needs it.
- **Consequences:** the "no DELETE, so the folder can't be swapped for a junction" rationale was wrong: correct it in the script comments (`:1486`, `:1587`), the `-LabPath` help, D20 here and the global OVERVIEW.md. The true guarantee is "can't delete or replace the two folders"; the junction case rests on the reparse-point checks in both scripts, which are load-bearing and must be commented as such. Backwards compatibility: none affected (1.0.0 unreleased).
- **Corrected 2026-12-26: four folders, not two.** The cap and the accepted junction case apply to every folder in `BuildFolders`: the two here (renamed in D23), `Builds\AlmaLinux` and `Builds\Debian`. The line numbers above are from 2026-12-08; this script's walk is in `TestLabAcl`, under the comment "Load-bearing (D22)".
- **Revisit if:** either script's reparse-point checks are removed or moved after an elevated write.

## D23: Windows build folders renamed (2026-12-09)

- **Decision (the human):** `Builds\Windows Client` and `Builds\Windows Server` replace `Builds\Client` and `Builds\Server`. Older entries here use the old names. No fallback: nothing with the old names was released, and the lab folder is refilled at each rebuild.

## D24: No lab switches on this script (2026-12-10)

- **Decision (the human):** This script takes no `-AD` or `-Linux` switch; `-Customization` always prepares for both labs. The prerequisites apply to every version of the lab, and the operator chooses which lab when customizing ISOs (`ozo-lab-customize-isos`) and creating VMs (`ozo-lab-create-vms`).

## D25: Missing default custom ISOs only warn (2026-12-10)

- **Decision (the human):** without `-CustomISOPaths`, `-Installation` checks all four default custom ISOs in Downloads and only warns about missing ones, naming the lab each is for; it never fails over them. A missing path given with `-CustomISOPaths` still fails (exit 1).
- **Why:** someone must be able to install only the Linux lab (or only the Active Directory lab). `ozo-lab-create-vms` reports a VM whose ISO is missing.
- **Details:** the step is Satisfied (the consultant's choice), and its message and the Summary name the labs. The Summary still starts "All prerequisites are satisfied", the phrase the README tells operators to wait for. The lab comes from the file name's prefix (`OZO-AD-Lab-`, `OZO-Linux-Lab-`).

## D26: D21's race, corrected reasoning (2026-12-10)

- D21 accepted the check-then-move race as Low because the file name is fixed. PaulBlart found that incomplete (OZO-Lab-Customize-ISOs D16, F2): object-manager links can choose the destination's full name. So the fixed name isn't what makes it Low: it's that the window is milliseconds, and the attacker must already run code as the operator.
- **Decision (the human, 2026-12-10):** the `SaveOperatorCopy` race is re-accepted as Low, with that corrected reasoning, as in Customize-ISOs.
- **PaulBlart, later the same day (Inferred, not tested): the impact is worse than that.** The saved file gets the operator's Full Control before the move, and a same-drive move keeps it, so a won race leaves a file in an administrator-only folder that the operator can rewrite, not only one with Microsoft-signed content. An oplock might also stretch the time window. Still Low here (opt-in).
- **Decision (the human, 2026-12-10, knowing that): re-accepted.** The operator keeps Full Control of the saved file; giving only read isn't worth the friction (global OVERVIEW.md, "Security against friction"). Closed.
- SECURITY.md has PaulBlart's sentence. The D22 junction residual isn't listed there. **Updated 2026-12-26:** it is now.

## D27: A moved-in ISO's kept permissions are accepted (2026-12-10)

- **Decision (the human, 2026-12-10):** no fix. Moving a file into the lab folder needs administrator permissions on the parent folder.
- **The risk accepted (PaulBlart, Low; he'd have fixed it before release):** `TestLabAcl` and `GetExplicitAllowRules` read only explicit permissions on items below the root. A same-volume move keeps the old parent's entries flagged inherited, so an ISO moved in from a loose folder keeps, for example, "Authenticated Users: Modify" and passes the check. A local user could then swap it after the hash check.
- **Alternative, not chosen:** also check inherited Allow entries on every item but the root and `Mount`'s contents. Accept Administrators, SYSTEM, the operator's SID, and OWNER RIGHTS inside `Builds`; warn about another local admin; refuse anyone else, suggesting `icacls "<item>" /reset /T /C` (never on the root or `Mount`). It would be a new refusal for operators.
- **Consequence:** the README's "If the folder already exists" section says to copy files in rather than move them (Commela).

## D28: The default custom ISOs are looked for in the desktop account's Downloads (2026-12-10)

- **Decision (the human):** without `-CustomISOPaths`, `-Installation` looks in the Downloads folder of the account signed in to the desktop, as OZO-Lab-Create-VMs (its D24) and OZO-Lab-Customize-ISOs do. If File Explorer runs as two accounts, or the account can't be found, it warns and doesn't guess. `-CustomISOPaths` is unchanged, and does no lookup.
- **Never guessing** includes an unknown desktop account, a missing profile and a missing or linked Downloads folder: the step is Satisfied (D25), its message says the ISOs weren't checked, and the Summary says so after "All prerequisites are satisfied".
- **The guard** (PaulBlart's F1 in OZO-Lab-Create-VMs), cut down the same day: an elevated look through a link in another account's folder could reach a network share and send the administrator's NetNTLM response. So, only when the desktop account isn't the running one, `[IO.File]::GetAttributes()`, which doesn't follow the last part of a path, checks that Downloads exists, can be read and isn't a link. Otherwise one message says the ISOs weren't checked. Then one `Test-Path` filter looks for the ISOs, for every account. The running account's own Downloads may be a link.
- **Why cut down:** PaulBlart found the first version (a check of each ISO, with a reason for each kind of item) right but overbuilt, and the human wants security weighed against friction and complexity (global OVERVIEW.md, "Security against friction").
- **Accepted as Low:** a linked ISO file inside another account's Downloads isn't refused. PaulBlart: an ordinary account can't plant a link to a share without Developer Mode or the symbolic-link privilege, and `Test-Path` probably doesn't follow the last part of a path (**Inferred**). Swapping Downloads for a link after the check needs a won race and the same privilege.
- `GetOwnerSid` now runs with `-WhatIf:$false`: `Invoke-CimMethod` obeys the script's `-WhatIf`, so the desktop account was never found with it, nor the `-Member` command the help promises.

## D29: Log messages for the hash checks, not a progress bar (2026-12-10)

- **Decision (the human):** make the script a little more verbose. A message says which ISO is being hashed and its size, after a download as well as for an existing ISO, and another says the hash matches. No progress bar: that would mean replacing `Get-FileHash` with our own code.
- "This can take a minute or two" appears only from 4 GB, so for the Windows ISOs (5.0 and 5.6 GB) but not the Linux ones (under 1 GB). Sizes are binary, as in File Explorer, with a decimal point in every culture.

## D30: The release pin is set, and tested against the folder check (2026-12-13)

- **Decision (consultant, at release step 2a; agreed by the human):** `-LabReleaseCommit` defaults to the OZO-Lab v2.0.0 commit, `fa926cf2b1cc5788b359ee3642ac100ddc12e09f`, from `git rev-parse v2.0.0^{commit}`; the release is immutable. The RELEASE STEP comment now says to change `-LabReleaseUri` and the SHA together at the next OZO-Lab release.
- **Kept:** the refusal of a non-hex value such as `SET-AT-RELEASE` (D13), and its regression test; it still guards a hand-passed placeholder.
- **Added (the human: "fixing now is almost always better than waiting"):** a unit test that the default is 40 lowercase hex digits and passes `TestReleaseCommit` for GitHub's `onezeroone-dev-OZO-Lab-<7 digits>` folder. A wrong but well-formed commit passes it by design; the exact-string default test guards which commit.
- **Updated 2026-12-26: the pin has moved twice since, by the same rule.** 1.0.2 moved it to v2.1.0 (`5cdc0b7cb2ac81e01b386aa09974b8e19b5c6605`) and 1.0.4 to v2.1.1 (`a3c9e77aa3532a792abcd0755fafd15abe585051`), the default in 1.0.5. The CHANGELOG records each move; the script has the current pin.
- **Revisit:** at the next OZO-Lab release; or if GitHub changes how it names zipball folders.

## D31: The shared OZO and OZOFiles functions replace the local copies (1.0.1, 2026-12-16)

- **Decision (consolidation plan 1, Phase 2; brief from the consultant, done by Pshelly):** 1.0.1 requires OZO 1.10.0 and OZOFiles 1.3.0 and drops its own downloader (`Copy-OZOLabStream`, `New-OZOLabHttpClient`, `Save-OZOLabDownload`) and the class methods `TestSidFormat`, `GetDesktopSids`, `GetAccountName`, `GetProfilePath`, `NewAdminOnlySecurity`, `TestAdminOnlyAcl`, `NewDirectoryWithSecurity` and `TestPendingRestartKey`. The models were OZO-Lab-Create-VMs 4eae774 and OZO-Lab-Customize-ISOs dd65a12.
- **Also adopted, though not in the brief's list:** `Resolve-OZOAccountName`, as both sibling scripts did; and `Get-OZOPendingReboot`, filtered to the "Component Based Servicing" and "Windows Update" signals so a pending computer rename still doesn't warn, inside a `Try` so a failed check still counts as none.
- **Kept local:** the ADK product-name check; `NewSecureDirectory` as a wrapper that adds the owner and empty-folder checks; the lab layout, ownership and operator-access code; `SaveOperatorCopy`; the account and group helpers.
- **Rule L4 (batch B review):** already met. The script downloads only into its admin-only temporary folder, made with `New-OZODirectoryWithSecurity`, or the lab's `ISO` folder, never into a *Downloads* folder; a unit test now says so.
- **A linked or uncheckable *Downloads* folder stays a warning** with the step Satisfied, as in 1.0.0: the script only checks whether the custom ISOs are there, never reads them, and refuses to look inside; the warning now names the folder. Open for PaulBlart and the human. **Closed:** PaulBlart's review (below) kept the warning, and the human agreed the threat model that records it (2026-12-26, D34).
- **The staging folder is created with `-CreateParents`**, so a `-LabPath` whose parent folders don't exist still works; those parents are created admin-only. The temporary folder and `Mount` need their parent to exist.
- **Behaviour changes** (CHANGELOG 1.0.1): the signer refusal names the issuer; an unreadable signature is a refusal; a junction above a new folder is refused; the *Downloads* warnings are reworded; the pending-restart check asks the update agent; the User-Agent says 1.0.1.
- **PaulBlart's review (e2170d0):** keep the *Downloads* warning, the signature refusals, the admin-only `-CreateParents` parents and the refusal of a mounted folder above `-LabPath`. L1 fixed: a link above `-LabPath` is now found before the download (`Get-OZOReparsePoint -Ancestors` on the nearest existing folder), and the module's own refusal at creation, kept as the guard against a race, gets the same advice in both catches. A failed link check refuses rather than proceeds.
- **Revisit:** if the *Downloads* folder starts being read rather than only checked for the ISOs.

## D32: Expand-Archive gets no -Confirm (1.0.2, 2026-12-19)

- **Problem (the human, OZO Lab rebuild 2026-12-19, REBUILD-2026-12-19.md item 7):** `-Customization` asked "Are you sure you want to perform this action? Performing the operation "Create Directory" on target "Destination: ...\extract\onezeroone-dev-OZO-Lab-fa926cf\WIM\Windows Server\"" more than 10 times while extracting the release.
- **Cause (Verified 2026-12-19, Pshelly):** the script called `Expand-Archive ... -Confirm:$false`. Windows PowerShell 5.1's `Microsoft.PowerShell.Archive` 1.0.1.0 sets `$isConfirm = $psboundparameters.ContainsKey("Confirm")`, which is true for `-Confirm:$false`, and creates each folder in the archive with `New-Item -Confirm:$isConfirm`, so every folder asks. PowerShell 7's module (1.2.7) extracts with `ZipFileExtensions.ExtractToDirectory` and doesn't ask. Reproduced with a two-folder zip: `Expand-Archive -LiteralPath <zip> -DestinationPath <folder> -Confirm:$false` in `powershell.exe -NoProfile -NonInteractive` fails with "Windows PowerShell is in NonInteractive mode"; without `-Confirm`, and in `pwsh -NonInteractive` either way, it extracts. The 1.0.1 unit test that every state-changing call passes `-Confirm:$false` required the bug; its mocks couldn't show it.
- **Decision (the human approved folding the fix into 1.0.2, 2026-12-19):** call `Expand-Archive` without `-Confirm`. The script's own confirmations are unchanged (one prompt from `Expand-Archive` itself remains possible; see *Left as is*): the script's own `ShouldProcess` ("Download and extract the OZO Lab release") still asks with `-Confirm` and declines with `-WhatIf`, before any extraction; no other call was affected (the rest are compiled cmdlets, CDXML functions or `New-OZODirectoryWithSecurity`, which honour `-Confirm:$false`). `#Requires` is unchanged.
- **Tests:** `Script.Tests.ps1` checks that `Expand-Archive` gets no `-Confirm`, and runs the script's own `Expand-Archive` line, word for word, on a nested zip in a `-NonInteractive` 5.1 child (and 7, if installed). The `Expand-Archive` double now throws when `-Confirm` is bound, so every download test fails on the old line; a `Prerequisites.Tests.ps1` regression test says so by name. Against the 1.0.1 line (only that line put back, 2026-12-19, pwsh 7.6.11): 131 of 496 fail, exit 131: both named regression tests, the 5.1 child, and every test that downloads the release, through the double; the 7 child passes, as expected. With the fix: 494 passed, 2 skipped, exit 0.
- **Tests added after Contesta's audit (2026-12-19, Pshelly):** the 5.1 child test (`Script.Tests.ps1`, "the script's Expand-Archive call extracts a release with folders") now prints the child's Microsoft.PowerShell.Archive version and is skipped, naming it, unless 5.1 ran 1.0.1.0, and matches the prompt text across 5.1's line wrap; the new "running the script with -Confirm, as the README says, adds no Expand-Archive prompt" runs the line, word for word, in a class method of an advanced script invoked with `-Confirm` in a `-NonInteractive` 5.1 and 7 child, and fails if the method sets the global `$ConfirmPreference` instead.
- **Left as is:** a script-module function such as `Expand-Archive` reads `$ConfirmPreference` from its module's scope and the global scope, not from the script's. So with no `-Confirm` passed, `Expand-Archive`'s own single prompt ("Expand-Archive" on the zip) can still appear when the global `$ConfirmPreference` is Medium or Low: when the operator set it so, or ran the script with `powershell.exe -File ... -Confirm`, where the script runs in the global scope. Run as the README says (`ozo-lab-implement-prerequisites -Customization` at an elevated prompt, with or without `-Confirm`), it never asks. Verified on 5.1 and 7. In 5.1 that one prompt replaces 1.0.1's prompt per folder; in 7 it is new, because 1.0.1's `-Confirm:$false` suppressed it. The CHANGELOG's 1.0.2 *Fixed* row says so.
- **Revisit:** if that remaining prompt matters, replace `Expand-Archive` with `[System.IO.Compression.ZipFile]::ExtractToDirectory`, which never asks (5.1 needs `Add-Type -AssemblyName System.IO.Compression.FileSystem`; check its path-traversal refusal on .NET Framework first); or if Microsoft.PowerShell.Archive in 5.1 is ever fixed.

## D33: An error that escapes the runner exits 1, after any results (1.0.3, 2026-12-19)

- **Problem (Verified 2026-12-19 by the consultant, 5.1 and 7.6.11):** `# MAIN` called the static helpers, `[OZOLabPrerequisites]::new()` and `Run()` with no `Try`. A .NET or method exception (for example the logger's `Write` throwing at `Run()`'s first line) or a strict-mode error ended only that statement, so a `-File` run carried on and exited 0 (`powershell-pitfalls.md`, "An exception that escapes a class constructor").
- **Decision (Pshelly's fix, modelled on OZO-Lab-Create-VMs 1.0.2):** a `Try` around everything in `# MAIN` that can throw; the `Catch` writes the results of any steps that ran (the host may already have changed), sets `$global:LASTEXITCODE = 1` and ends with `$PSCmdlet.ThrowTerminatingError($_)`. The success path (results, then `exit $Runner.ExitCode`: 0, 3010 or 1) is unchanged.
- **Edge case (the human chose exit 1, 2026-12-19):** if every step finishes and only the final "Process complete." log write throws, 1.0.2 exited with the code from the results (3010 if a restart was needed, only because the bug let the run carry on); 1.0.3 exits 1. Reason: a failing logger is a real fault (the run's log is incomplete), and one rule is simpler to rely on than a special case. Cost: a caller waiting for 3010 sees 1 in that case; a rerun reports the restart.
- **Revisit:** if a caller is found to depend on 3010 surviving a logger failure.

## D34: The member threat model, agreed; exact module versions decided (2026-12-26, the human)

- **Decision:** [THREAT-MODEL.md](THREAT-MODEL.md) is agreed; tier **Published**. Drafted by PaulBlart with the code open (1.0.4); the consultant checked its claims against the code; the human decided each choice.
- **Rule for old accepted findings (all four OZO Lab repos):** one whose attacker is out of scope since 2026-12-26 stays an accepted-risk row only if the record already has its own reopening condition; otherwise it is under "Noted, no change". Rows kept: D16, D22, D28 (condition from D31). Moved to "Noted": the `SaveOperatorCopy` race (D21 F1, D26), hard links in `Builds` (D21 F2), child owners (D12 note), the moved-in ISO (D27).
- **D27 is out of scope:** the file is writable by others only because an administrator moved it in, where the README says to copy.
- **Exact module versions (the human):** every OZO Lab script requires its modules by exact version. This restores the OZO Lab overview's "Pins are exact, including dependencies" (2026-12-07/08). **Not built.** Costs named to the human: operators with only a newer module version are refused at start (a break for existing callers), a script release for each module release, new README install commands. Pshelly's opinion comes before the design.
- **A diff-scoped security review is queued** (the human): 1.0.1 to 1.0.4, plus `-LabReleaseUri`, which reaches `Invoke-RestMethod` (`ozo-lab-implement-prerequisites.ps1:1048`) with no https check though D21 F5 says an http URI is refused (read, not run).
- **Why:** `~/Git/Orchestrator/claude/knowledge/security-reviews.md`; choices and reasons in `~/Git/Orchestrator/claude/reviews/2026-12-26-paulblart-ozo-lab-implement-prerequisites-member-model.md`.
- **Revisit if:** the shared model's scope changes.

## D35: Exact module versions, built (2026-12-26, the human; plan `ozo-lab-exact-module-versions-plan-1.md`)

- **Decided by the human:** the script requires OZO 1.11.0, OZOLogger 1.2.1 and OZOFiles 1.4.0 by `RequiredVersion` (the latest published on 2026-12-26). The break is accepted: without the exact versions the script is refused at start, exit 1. A pin moves later only when the script needs a newer module. Patch release (1.0.5). The README names no module version and relies on `Install-Script`, which installs the exact versions beside others (Verified on the lab client and against the real Gallery: `~/Git/Orchestrator/claude/global-projects/ozo-lab/EXACT-MODULE-VERSIONS-INSTALL-TEST.md`). Tests take the modules from the module repos' Git tags.
- **OZOLogger is listed ahead of OZOFiles** so OZOFiles' own minimum is met by the exact logger and one logger loads (Pshelly's design; mutants prove the order is tested).
- **Independent, for review:** `.NOTES` names the exact versions (the script changes with every pin anyway, and `Get-Help` is the only place a 5.1 operator can read the version the refusal leaves out; alternative: version-free like the README). The README troubleshooting entry gives `Install-Script -Name <script> -Force` only; PSResourceGet's `Install-PSResource -Reinstall` and `Update-Script` are not mentioned (alternative: add a sentence; parked in STATUS). The lead-in before the shared requirements sentences differs slightly between the three READMEs.
- D34's "not built" is now built on `development`.
- **Superseded in part by D36:** the OZOLogger pin is 1.2.2, not 1.2.1. The rest stands.
- **Answered since (the human, plan decision 10, 2026-12-26):** the README troubleshooting entry now has one PSResourceGet sentence (`Install-PSResource -Name <script> -Reinstall`); `Update-Script` stays unmentioned.

## D36: The OZOLogger pin is 1.2.2, not 1.2.1 (2026-12-26, the human; plan decision 8)

- **Decided by the human:** OZOLogger 1.2.2 (GPL-3.0-only) was released first, and the script requires it exactly. This replaces the OZOLogger half of D35. OZO 1.11.0 and OZOFiles 1.4.0 stay, and the script is still 1.0.5, not yet released.
- **Why:** the pinned logger is then GPL-3.0-only like the script, and it carries the truncation fix.
- **Cost:** one more release before the three script releases.
- **Not repeated:** the lab-VM install test. Only a version value changes; the clean-VM `Install-Script` from the real Gallery after the release covers the new value.
- **Built (Pshelly):** line 2 of the script, `.NOTES`, the unreleased 1.0.5 CHANGELOG row, and the tests, which take OZOLogger from the tag `v1.2.2`. The tests' other-version fakes moved with the pin: newer 1.2.3, older 1.2.1 (a real version, and one 1.0.4 accepted). No other script logic changed.

## D37: The test runner exits 1 on any failure, not the failure count (2026-12-26, the human)

- **Decided by the human:** `Tests/Invoke-UnitTests.ps1` exits 1 when the run didn't pass, whatever the number of failures, and 0 when it passed, as before. Fixed now, so the three OZO Lab script repos' runners behave alike in this release (OZO-Lab-Customize-ISOs and OZO-Lab-Create-VMs changed the same day).
- **Why:** it exited with the number of failed tests, test files and setup blocks. Git Bash, which is how agents start the 5.1 run, keeps an exit code modulo 256, so 256 failures read as 0, a pass (`~/Git/Orchestrator/claude/knowledge/powershell-pitfalls.md`, "failure count").
- **Kept:** a test file that fails to load, or a failed `BeforeAll`, still fails the run; the parameters; exit 1 in an elevated session.
- **Added by Pshelly, for review:** the runner now writes the numbers the exit code used to carry, `Failed: <n> test(s), <n> test file(s), <n> setup block(s)`, on a failed run only, and `Skipped tests: <n>` in every run (the line OZO-Lab-Customize-ISOs has). No `-Path` or `-ExpectedSkipped` at the time: neither was asked for here. **Updated 2026-12-26, after the release of 1.0.5:** the runner now has `-Path` (Contesta's finding; KNOWLEDGE.md, "Environment and commands"); still no `-ExpectedSkipped`.
- **Scope:** developer tooling. `Tests/` is `export-ignore` and isn't in the Gallery package, so there is no CHANGELOG row (the two sibling repos have none either).
- **Tests:** `Tests/Unit/Runner.Tests.ps1`.

## D38: Refuse 32-bit Windows PowerShell (2026-12-26, the human; not built)

- **Decided by the human:** started from 32-bit Windows PowerShell on 64-bit Windows, the script stops at its first check, before anything changes, with a plain message to run it in 64-bit PowerShell, and exits 1. It ships with the next release that changes behaviour, together with the https check on `-LabReleaseUri`.
- **Why:** 32-bit Windows PowerShell 5.1 has no `Microsoft.PowerShell.LocalAccounts` module (**Verified** 2026-12-26), so `-Member` fails with "Unable to find the account", the wrong reason. The LocalGroup step uses `Get-LocalGroup` too, so a run without `-Member` would fail there, after the Feature step may already have turned Hyper-V on (**Inferred**, read from the code, not run).
- **Backwards compatibility:** a 32-bit run that turns the group step off might work today and would be refused. The human accepted that.
- **Not chosen:** a relaunch in 64-bit PowerShell (many parameters to pass on safely while elevated, for a rare case); accepting the wrong message as a known limitation.
