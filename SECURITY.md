# Security policy

## Supported versions
Only the latest release of `ozo-lab-implement-prerequisites` gets security fixes. The scripts it replaces, `ozo-ad-lab-implement-customization-prerequisites` and `ozo-ad-lab-implement-installation-prerequisites`, aren't maintained.

## Reporting a vulnerability
Please report security problems privately, not in a public issue:

- **Preferred:** use GitHub's private vulnerability reporting: on this repository's **Security** tab, select **Report a vulnerability**.
- **Or by email:** alievertz@onezeroone.dev.

Say which version you used, what you found and how to reproduce it. This is a one-person project maintained in spare time: reports are read and answered as soon as possible, but there's no guaranteed response time, and fixes come with no warranty (see [License](README.md#license)).

## Attacks from accounts on the same computer
On the computer that runs the lab's scripts, an attack from another account counts as a vulnerability when it works every time, with only a standard user's rights, through a path that such an account controls by default (for example, a folder it's allowed to create). It isn't treated as a vulnerability if it depends on winning a race, on the right to create symbolic links (or Developer Mode), or on code already running as an administrator or as the operator. Finding out whether a file exists, or stalling or failing a run, isn't treated as one either. The operator is the person who runs the lab's scripts; that includes their everyday account once it's in the Hyper-V Administrators group, which is close to full administrator access.

Two known cases for this script fall outside that limit: the operator can turn a folder in `Builds` into a junction, which the lab's scripts refuse before they change anything there as administrator; and `-Installation` doesn't refuse a custom ISO that is itself a link in another account's *Downloads* folder, where it only checks that the ISOs exist. The [threat model](agents-documentation/THREAT-MODEL.md) gives the reasons, and what else is in and out of scope. If you aren't sure whether something counts, report it.

## Risks accepted by design
This script prepares a host for a disposable test lab. Some of what it sets up is deliberate and documented. Reports about these alone aren't treated as vulnerabilities:

- **Hyper-V Administrators membership.** The script adds an account to the Hyper-V Administrators group so you can run the lab without elevating. That membership is close to full administrator access to the computer. The README explains how to choose the account and how to remove the membership.
- **A narrow race in the lab-folder checks.** If a local user creates `C:\ozo-lab` before the script runs, they could in theory swap it for a junction to an administrator-only folder between two of the script's checks, then swap it back, so that the script trusts a folder they control. It would take two swaps within milliseconds, a suitable administrator-only folder to point at, and an attacker who can already sign in to the computer. If you share the computer with users you don't trust, run the script before anyone else can create `C:\ozo-lab`, or delete any `C:\ozo-lab` you didn't create.
- **A narrow race when saving a copy.** If you pass `-WinAdkPath` or `-LabZipPath`, malicious software already running as the operator could swap a folder at the right moment, so that the script saves the copy in an administrator-only folder instead. To avoid it, leave out both parameters, or give a path in a folder that only administrators can change.
- **What an administrator puts in the lab folder.** A file moved into `C:\ozo-lab` can keep its old permissions, which may let other accounts change it, and the script may not notice. The script also checks who owns the lab folder, but not who owns each item in it. Copy files in rather than move them.
- **The lab's passwords are published on purpose.** Keep the lab on its own disposable network: never connect its switch to your local network (LAN) or expose it with port forwarding, and never reuse these passwords or the lab VMs for anything real.
- **The lab network isn't fully isolated: lab VMs can reach your LAN** through network address translation (NAT), with the host's IP address. So treat them as untrusted, and don't rely on the host's address to protect anything on your LAN.

A way around one of these safeguards is still worth reporting: for example, a way to make the script run an installer that isn't Microsoft's, to expand a release archive it didn't pin, or to write into the lab folder as anyone but an administrator or the operator (who may change files in `Builds`), within the [limits on attacks from the same computer](#attacks-from-accounts-on-the-same-computer).
