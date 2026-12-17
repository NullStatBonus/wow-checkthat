## Context
The stock editor and icon selector update different fields. A single harness body cannot represent separate macro slots.

## Goals
Verify that the stock handler saves exactly once and that subsequent reads see the changed slot.

## Decisions
Use the existing account-first lookup, validate optional fields before mutation and report combat blocks. Observe stock dispatch through a post-hook. Keep the fixture index stable.

## Risks
Native rename ordering is unmeasured. An in-memory edit cannot establish disk persistence.

## Non-Goals
Macro execution and live storage remain outside #863 and #547.
