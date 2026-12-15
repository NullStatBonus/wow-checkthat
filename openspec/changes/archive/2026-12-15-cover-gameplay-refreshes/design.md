## Context
Both pins expose event payloads and existing stock handlers. Preserve those handlers and extend the underlying state providers.

## Goals
Support addon reactions to world changes, collection changes, loot notices and item confirmations.

## Decisions
Use retained target identity, accepted duel boundaries and explicit pitch values. Compare supplied collection snapshots. Queue custom set updates after real edits. Match a merchant confirmation to the cursor, item and merchant. Keep loot displays independent of inventory.

## Risks
The pins do not establish native timing. Require explicit data for cosmetic alerts and loot displays. The generic wardrobe refresh omits optional detail fields.

## Non-Goals
Timing calibration remains in #494. Other catalog events remain under #877.
