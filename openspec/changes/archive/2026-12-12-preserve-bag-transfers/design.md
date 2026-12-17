## Context

Pickup leaves the stack in its source slot until placement.

## Goals / Non-Goals

Conserve inventory and keep observers consistent. Live automatic placement ordering remains unmeasured.

## Decisions

Move the slot record and validate its item ID before placement or deletion. Check cursor identity before a delayed deletion. Deliver one update per affected bag after committing both slots.

## Risks / Trade-offs

Item ID cannot distinguish replacements by an identical item in the same slot.
