## Why

An Era quest completion exposed an extra sixth return in the simulator (#991). Addons could depend on an item ID that the client did not supply.

## What Changes

- Match the observed Era choice arity and preserve the quality field.
- Make the observation comparison distinguish the Era and Forever results.

## Capabilities

### New Capabilities

### Modified Capabilities

- `client-probe` compares quest choice shapes with the matching client.

## Impact

Level 9 quest choices, simulator signature metadata, score evidence, tests and contract notes. No player action or format change.
