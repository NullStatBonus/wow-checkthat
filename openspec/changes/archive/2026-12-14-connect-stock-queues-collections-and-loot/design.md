## Context
Both queue files define global helpers within a block. Some defaults also mask loaded source functions. Engine queries require fixture data.

## Goals
Use the pinned source for UI behavior and keep the existing fixture records authoritative for engine state.

## Decisions
Resolve nested queue definitions by file and prefix. Allow reviewed SharedXML helpers to replace defaults. Route stock collection shortcuts through the panel bridge and weekly rewards through the active interaction manager. Model protocol pairs separately from IP versions. Use explicit bank, loot and group fixtures. Match renown by faction ID.

## Risks
Lock response timing is simulated. The stock collection shortcuts need journal panel objects from the fixture. Fixture range flags do not measure a client distance threshold.

## Non-Goals
Unmeasured keyring slots, world loot click effects and other missing engine data remain under #547. Further callback calibration remains under #545.
