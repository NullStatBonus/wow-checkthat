## Context

The pinned harness loads utility scripts, some full panels, fixture state and names from a client census. These sources expose different capabilities under the same global names.

## Goals / Non-Goals

Give authors a searchable inventory and reproducible tests for their exact client. Keep offline and native claims separate. Protected clicks, real services and native font matching remain in WoW. Track remaining interactions in [dialogs](https://github.com/NullStatBonus/wow-checkthat/issues/1040), [trade and storage](https://github.com/NullStatBonus/wow-checkthat/issues/1041), [groups and social](https://github.com/NullStatBonus/wow-checkthat/issues/1042), [world](https://github.com/NullStatBonus/wow-checkthat/issues/1043), [character and combat](https://github.com/NullStatBonus/wow-checkthat/issues/1044) and [interface](https://github.com/NullStatBonus/wow-checkthat/issues/1045).

## Decisions

- Follow each client's TOC and included files. Attribute every candidate to its source and distinguish load paths. Use the existing corpus as a priority signal.
- Tie coverage to named passing tests on the matching pin. Restrict each claim to the exercised controls. A name, successful addon load or artificial host cannot establish stock behavior.
- Preserve the current stock loader and extend it only for demonstrated gaps. Reuse the script dispatcher for resize and test the rendered consequence.
- Generate the report and compare reviewed evidence during the existing concurrent pin checks. Keep Playwright in the separate visual workflow.

## Risks / Trade-offs

Static discovery cannot determine all generated names or runtime gates. Label uncertainty and retain a route to add evidence. A pinned script change may require review even if the resulting interaction remains stable.
