## Context
Blizzard Lua owns dialog buttons and toast presentation. Pinned engine documentation specifies the event arguments.

## Goals
Support addon callbacks through real provider calls and explicit state transitions.

## Decisions
Use stable account and invitation IDs. Read tabard and book state from the open interaction or document. Let Blizzard widget handlers invoke the fake engine. Preserve the distinction between initial snapshots and changes.

## Risks
Live chat defaults, prices, server responses and callback timing remain unmeasured. Tests pin fixture choices.

## Non-Goals
Quest sorting without a native ordering contract and automatic display frame wiring remain under #547. Additional event paths remain under #545.
