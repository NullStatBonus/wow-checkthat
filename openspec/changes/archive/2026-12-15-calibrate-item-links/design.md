## Context
The collector strips character-specific fields. I20 retains the link structure for 18 fixed queries on each client.

## Goals
Use captured structures in #494 calibration. Keep client data out of the generated links.

## Decisions
Build missing or blank links from the current simulated character. Track generated items weakly to refresh them across level changes. Keep explicit links intact. Exercise the Era legacy alias only with its stock Lua provider.

## Risks
The captures use level 10. Link updates on later level changes are simulated. I19 provides six negative results and no positive example.

## Non-Goals
No new range classification or stock UI replacement.
