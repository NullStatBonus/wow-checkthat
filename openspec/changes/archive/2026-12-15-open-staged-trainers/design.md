## Context
Both inventories expose OpenTrainer. Neither pinned UI implements it. Both document a synchronous TRAINER_SHOW event.

## Goals
Exercise addon callbacks with controlled service data.

## Decisions
Require a boolean open field. Set it before dispatch to handle reentrant calls. Keep existing service visibility and close semantics.

## Risks
The call has no measured response. Record chosen behavior and report unsupported calls as empty.

## Non-Goals
Live NPC access and client response calibration remain under #547 and #494.
