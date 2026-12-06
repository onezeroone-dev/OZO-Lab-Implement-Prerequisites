# OZO Lab Implement Prerequisites Change Log

|Date|Version|Comment|
|----|-------|-------|
|2026-Dec-05|1.0.0|Initial release. Replaces `ozo-ad-lab-implement-customization-prerequisites` and `ozo-ad-lab-implement-installation-prerequisites`, as the `-Customization` and `-Installation` modes of one script. See the README's "Upgrading from the earlier scripts" section for the parameter changes.|
|2026-Dec-05|1.0.0|Security: an existing lab folder is refused if other accounts can change it, if it isn't owned by Administrators or SYSTEM, or if it is or holds a junction or symbolic link (the `Mount` folder is checked but not searched). The script never changes an existing folder's permissions.|
|2026-Dec-05|1.0.0|Security: the staging and temporary folders are created with their administrators-only permissions already set, and the release is moved into place only if the lab folder still doesn't exist.|
|2026-Dec-05|1.0.0|Reliability: an evaluation ISO that another program has open fails its step with a message to close that program; a download whose target name is taken by a folder fails instead of being saved inside it; and an unexpected error is recorded as a failed `Unexpected` step, with a summary and exit code 1. The customization summary links to the current Part II page.|
|2026-Dec-05|1.0.0|Tests: live tests for folder ownership, refusals and junctions on a real disk, including a junction under `Mount`, which is accepted, alongside the ADK installer check.|
|2026-Dec-05|1.0.0|Security: a path given to `-WinAdkPath` or `-LabZipPath` is never used in place. The installer and the archive are always downloaded, checked and used in the administrators-only temporary folder, and a copy is saved at the given path for you to keep; the script never reads it. Behaviour change from `ozo-ad-lab-implement-customization-prerequisites`: `-LabZipPath` (`-OZOADLabZipPath`) used to remove the archive after extraction, and now a copy stays there.|
|2026-Dec-05|1.0.0|Reliability: if recording an unexpected error itself fails, the script still exits with 1 and reports the problem on the error stream.|
|2026-Dec-05|1.0.0|Documentation: the help, the summary and the README link to the renamed OZO Lab series pages (`onezeroone.dev/ozo-lab-part-*`).|
|2026-Dec-05|1.0.0|Packaging: the PSScriptInfo `.EXTERNALMODULEDEPENDENCIES` field is empty, so `Install-Script` installs the OZO and OZOLogger modules from the PowerShell Gallery along with the script.|
