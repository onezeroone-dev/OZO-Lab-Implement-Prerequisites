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
