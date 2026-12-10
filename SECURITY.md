# Security policy

## Supported versions
Only the latest release of `ozo-lab-implement-prerequisites` gets security fixes. The scripts it replaces, `ozo-ad-lab-implement-customization-prerequisites` and `ozo-ad-lab-implement-installation-prerequisites`, aren't maintained.

## Reporting a vulnerability
Please report security problems privately, not in a public issue:

- **Preferred:** use GitHub's private vulnerability reporting: on this repository's **Security** tab, select **Report a vulnerability**.
- **Or by email:** alievertz@onezeroone.dev.

Say which version you used, what you found and how to reproduce it. This is a one-person project maintained in spare time: reports are read and answered as soon as possible, but there's no guaranteed response time, and fixes come with no warranty (see [License](README.md#license)).

## Risks accepted by design
This script prepares a host for a disposable test lab. Some of what it sets up is deliberate and documented. Reports about these alone aren't treated as vulnerabilities:

- **Hyper-V Administrators membership.** The script adds an account to the Hyper-V Administrators group so you can run the lab without elevating. That membership is close to full administrator access to the computer. The README explains how to choose the account and how to remove the membership.
- **A narrow race in the lab-folder checks.** If a local user creates `C:\ozo-lab` before the script runs, they could in theory swap it for a junction to an administrator-only folder between two of the script's checks, then swap it back, so that the script trusts a folder they control. It would take two swaps within milliseconds, a suitable administrator-only folder to point at, and an attacker who can already sign in to the computer. If you share the computer with users you don't trust, run the script before anyone else can create `C:\ozo-lab`, or delete any `C:\ozo-lab` you didn't create.
- **A narrow race when saving a copy.** If you pass `-WinAdkPath` or `-LabZipPath`, malicious software already running as the operator could swap a folder at the right moment, so that the script saves the copy in an administrator-only folder instead. To avoid it, leave out both parameters, or give a path in a folder that only administrators can change.
- **The lab's passwords are published on purpose.** Keep the lab on its own disposable network: never connect its switch to your local network (LAN) or expose it with port forwarding, and never reuse these passwords or the lab VMs for anything real.
- **The lab network isn't fully isolated: lab VMs can reach your LAN** through network address translation (NAT), with the host's IP address. So treat them as untrusted, and don't rely on the host's address to protect anything on your LAN.

A way around one of these safeguards is still worth reporting: for example, a way to make the script run an installer that isn't Microsoft's, to expand a release archive it didn't pin, or to write into the lab folder as anyone but an administrator or the operator (who may change files in `Builds`), other than through the lab-folder race above.
