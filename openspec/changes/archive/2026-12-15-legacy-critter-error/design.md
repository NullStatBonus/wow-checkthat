## Context
The Forever census contains SummonRandomCritter. The historical API documents a UI error after deprecation. Shared SlashCommands uses the modern journal API.

## Goals
Exercise an addon's error handler while preserving the summoned companion.

## Decisions
Validate a supplied payload before changing journal state. Use the existing event queue and report a default when the payload is unknown.

## Risks
The historical behavior has no direct Forever sample. A simulated error cannot establish the actual message, code or timing.

## Non-Goals
Live calibration remains in #494. Inventory tracking remains in #547.
