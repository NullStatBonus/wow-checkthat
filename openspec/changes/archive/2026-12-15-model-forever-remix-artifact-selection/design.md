## Context
The Forever artifact panel clears its item on hide. Tutorial callers read equipped slots.

## Goals
Preserve optional tuple positions and keep the selection separate from the equipment catalog.

## Decisions
Validate the snapshot before replacement. Copy art results. Keep missing fixtures unresolved.

## Risks
Persistence of equipped slots and cameras after clearing is a simulator assumption.

## Non-Goals
Season activation, native panel availability and event timing remain unverified under #547.
