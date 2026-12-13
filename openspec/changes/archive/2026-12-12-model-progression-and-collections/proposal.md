## Why

Progression and collection calls on the two client surfaces still return defaults independent of character state.

## What changes

Use currency balances, collection records, quests and spell banks for level 9 queries and local actions.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` uses character and account state for progression queries.

## Impact

Offline Lua harness, fixture documentation and grouped regressions.
