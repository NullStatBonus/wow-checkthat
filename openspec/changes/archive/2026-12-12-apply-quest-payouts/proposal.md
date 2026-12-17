## Why

A turn-in can consume a quest without paying items or XP (#551). Reloading can restore the completed quest and expose stale money and bags to addons (#552).

## What Changes

Stage fixed and selected rewards before applying a payout, model XP and level changes, carry the transaction through reload and retain measured item stack limits.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` – atomic quest rewards and same-character reload visibility.

## Impact

Level 9 character and runner behavior, CTProbe item harvest and optional item recording revision 2. Old item files remain readable.
