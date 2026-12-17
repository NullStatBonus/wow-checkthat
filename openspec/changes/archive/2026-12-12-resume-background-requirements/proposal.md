## Why

A selected background check could wait forever if a dependency loaded after the run started. Undo could move the manual card to the background step (#522).

## What Changes

Poll pending prerequisites with the card hidden and retain foreground focus on Undo.

## Capabilities

### Modified Capabilities

- `run-evidence` handles late prerequisites and retries.

## Impact

The live runner, card timer, tests and documentation. Existing saved records and plans keep their formats.
