# Threat model

This file says what this repository protects, against whom, and which risks
are accepted. Security findings are rated against it.

Agreed with the human: 2026-12-26. Last security review: 2026-12-26 (round 1; the changes from 1.0.1 to 1.0.5).

**Inherits from:** OZO Lab, the threat model shared by the lab's repositories. It's kept privately; what a reader needs from it is in [SECURITY.md](../SECURITY.md).

**Tier:** Published: other people install it from the PowerShell Gallery and run it as administrator; it listens on no network and holds nobody else's data.

Drafted by PaulBlart on 2026-12-26 with the code open (version 1.0.4). "D12" and
the like are entries in `DECISIONS.md`. This file holds only what this repo
adds to the shared model.

## Worth protecting

- **The lab folder** (`C:\ozo-lab`, or `-LabPath`). `ozo-lab-customize-isos`
  builds the ISOs from it and mounts Windows images in it, elevated. Whoever
  can change `ISO`, `WIM` or `Mount` chooses what an elevated script reads
  and what every lab VM installs.
- **The script's temporary folder.** The Windows ADK installer runs from it
  as administrator, and the release archive is expanded there.
- **Who gets Hyper-V Administrators.** The script chooses the account
  (`-Member`, or the desktop account it finds and asks about).

## In scope

- **What this script downloads,** each with its own check, always inside the
  temporary folder or the lab's `ISO` folder (D15, D31):
  - the Windows ADK installer: a valid signature, Microsoft as signer and
    issuer, and the ADK's product name (D8);
  - the OZO Lab release: a pinned release and its commit, read from the name
    GitHub gives the archive's top folder (D13, D30);
  - the four installer ISOs: a pinned SHA-256, checked again on every run;
  - every file download: https only, at every redirect (D21 F5, D31). The
    request for the release's details isn't checked: a `-LabReleaseUri`
    that isn't https is used as given.
- **The modules it loads into the elevated session** (OZO, OZOFiles,
  OZOLogger). From version 1.0.5 the script requires an exact version of
  each, and `Install-Script` installs those versions beside any others
  (D35). This limits accidents and drift: a newer version published under
  those names isn't loaded until a release of this script moves the pin.
  It isn't a defence against someone who can publish as the author, who
  can publish this script with any pin. It is a version number, not a
  hash: nothing checks a module's files or signature when it loads. A fix
  in a module reaches operators only with a release of this script.
- **Paths another person's account controls by default:**
  - the lab folder before the first run. An existing folder is kept only if
    Administrators or SYSTEM own it, it inherits nothing, it gives no
    permissions beyond the documented ones, and neither it nor anything in
    it is a link; a folder that appears during the download is refused
    (D12, D20, D22). These checks come before every elevated write;
  - a link above `-LabPath` (refused before the download; D31);
  - a `-WinAdkPath` or `-LabZipPath` in a folder others can write to. The
    path only receives a copy, and the script never reads it back (D15,
    D21 F1);
  - in `-Installation`, the *Downloads* folder of the desktop account, which
    is only checked for the ISOs and never read (D28, D31).
- **The script doing harm by itself.** It never restarts without asking and
  leaves nothing behind to run after a restart (D6). In an existing lab
  folder it adds only the operator's access and a missing `Mount` (D19,
  D20). It deletes only its own temporary and staging folders, a download
  that fails its check, and an ordinary file already at a `-WinAdkPath` or
  `-LabZipPath` the operator named.

## Out of scope

- **Values the operator passes:** another `-WinAdkFileUri`, a
  `-LabReleaseUri` with its own `-LabReleaseCommit`, an ISO source without a
  hash, another `-LocalGroup`. An administrator choosing their own sources
  already has what the script would give them.
- **The operator changing what is in `Builds`.** The script gives that
  account the right to (D20), and the shared model puts it out of scope.
- **The two scripts this one replaces.** They stay on the PowerShell Gallery
  unchanged and get no fixes (D4; `SECURITY.md`).

## Safety mechanisms

- **The `-Member` refusals:** well-known accounts and groups, Guest, Domain
  Users, Domain Guests, Domain Computers, local groups (D7, D14). They guard
  an administrator against a mistake.
- **The warnings and prompts:** the account isn't a local administrator; the
  yes-or-no question before a restart; a restart pending from other updates;
  missing custom ISOs (D25); an extra permission held by a local
  administrator (D20).
- **Two desktop accounts stop the run:** with File Explorer running as
  more than one account, the script fails its first step rather than guess
  which one is the operator.
- **Rerun guards:** `.partial` download names; a folder with a download's
  name stops the step; an existing ISO that fails its hash is kept, not
  deleted; a commit pin that isn't hexadecimal is refused (D13).

## Accepted risks

All were rated Low when accepted, and each reopening condition is the
record's own. An accepted finding whose attacker is out of scope since
2026-12-26, and which has no such condition on record, is under "Noted, no
change".

| # | Risk accepted | Why | Accepted | Reopen when |
|---|---|---|---|---|
| 1 | A local user who creates the lab folder first could swap it for a junction between two of the script's checks, and back, so that the script trusts it (D16). Out of scope since 2026-12-26: a race. | Two swaps within milliseconds and a suitable target folder; holding the folder open would cost more code than the risk is worth. | 2026-12-05 | The script moves to a compiled module, or a simpler way to hold the folder turns up. |
| 2 | The operator can empty one of the `Builds` folders and turn it into a junction in place (D22). Out of scope since 2026-12-26: the operator's own account. | Both scripts refuse a link in the lab folder before any elevated write. | 2026-12-08 | Either script's link checks are removed, or moved after an elevated write. |
| 3 | In `-Installation`, an ISO file that is itself a link, in another account's *Downloads* folder, isn't refused (D28). Out of scope since 2026-12-26: needs the symbolic-link right, or a race. | The folder itself is checked; an ordinary account can't plant such a link. | 2026-12-10 | The script starts to read the *Downloads* folder, not only check it for the ISOs. |

## Noted, no change

- With `-WinAdkPath` or `-LabZipPath`, software already running as the
  operator could swap a folder at the right moment, so that the copy is
  saved in an administrator-only folder, where the operator keeps full
  control of it. Precondition: the operator's own account, and a race of
  milliseconds. Low; accepted 2026-12-07 and again 2026-12-10 (D21, D26).
  Out of scope since 2026-12-26. It matters again if any lab script starts
  to read the saved copy.
- Hard links inside `Builds` aren't refused. Precondition: write access to
  `Builds`, which only the operator has. Accepted 2026-12-07 (D21, "Not
  doing F2"). Out of scope since 2026-12-26.
- Only the lab folder's own owner is checked, not the owner of each item
  inside. Precondition: an administrator makes a standard account the owner
  of an item. Informational (2026-12-10, D12, note); out of scope.
- A file moved into the lab folder can keep permissions from its old
  folder, and the script doesn't notice; another account could then change
  it after its hash check. Precondition: an administrator moves the file
  in, where the README says to copy. Low; accepted 2026-12-10 (D27). Out of
  scope since 2026-12-26. It matters again if a lab script moves a file
  into the lab folder, or the README stops saying to copy.
- `-Member` can't tell a domain or Microsoft Entra ID group from a user, so
  a group could be added to Hyper-V Administrators. Precondition: the
  elevated operator passes a group, against the help. Low (2026-12-05, D14).
- The operator's own access to the lab folder (read everywhere, change in
  `Builds`). Low (2026-12-07, D20); out of scope since 2026-12-26.
- A linked or uncheckable *Downloads* folder of another account only warns,
  and the step still reports `Satisfied`. Precondition: that account made
  its own *Downloads* a link. Kept as it is (2026-12-16, D31).
- Windows Server hosts take a different code path, which hasn't been run on
  a real server. Informational (2026-12-05, D10).
- Microsoft Entra ID accounts are expected to work with `-Member`, but
  haven't been tested. Informational (2026-12-05, D7).
- `-LabReleaseUri` isn't refused when it isn't https, though the file
  downloads are. Precondition: the operator passes an http address and
  an attacker is on the network path. Low (review of 2026-12-26).
- A module with the required version number in a folder that comes
  earlier on the module path is loaded in place of the installed one.
  Precondition: write access to the module folders or the module path of
  the account that runs the script, which is that account or an
  administrator. Out of scope. Review of 2026-12-26.
- In a PowerShell session that has also loaded a newer version of a
  required module (by `Import-Module`, or by calling a command that only
  the newer version has), a later run in that session calls the newer
  version. Precondition: none; no attacker. A new session loads only the
  required versions. Informational; review of 2026-12-26.
