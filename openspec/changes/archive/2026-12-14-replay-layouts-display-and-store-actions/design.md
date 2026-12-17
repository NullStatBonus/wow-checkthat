## Context
The pinned layout dialogs use opaque strings. The stock settings and store scripts depend on engine state.

## Goals
Exercise the stock UI against explicit fixture data and report missing evidence for unknown layout conversions.

## Decisions
Compare the complete documented layout structure before export. Use independent import copies. Delegate supported bindings to existing fake actions. Keep all account and window effects in the fixture. Resolve the stock store toggle inside the existing global sandbox.

## Risks
Dialog rules approximate name validation. Account service timing and gamepad rendering remain unmeasured.

## Non-Goals
The native layout codec, live purchases and unsupported binding commands remain outside this change under #547.
