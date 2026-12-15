## Context
The widget copy test starts without game data. A second regression starts Era after an outer Forever client has hidden loaders. These paths reproduce #872 and #873.

## Goals
Keep bare widget tests usable and preserve outer globals on nested runs.

## Decisions
Require the relevant enums for combat audio and limited input setup. Bind stock panels only with game data. Pass require privately to the harness and restore host file loaders after a nested run. Initialize a separate EventUtil for the inner client.

## Risks
The bare setup cannot supply census-backed panels. Full fixtures still install them. The synthetic measurement tests use UnitPowerDisplayMod because UnitNumPowerBarTimers now follows live fixture auras.

## Non-Goals
The animation group type defect remains under #871.
