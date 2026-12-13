## Why

Reading two large client saves dominates local behavior comparison (#521).

## What Changes

Scan quoted literals in chunks and encode strings with the Python standard library.

## Capabilities

### Modified Capabilities

- `test-execution` preserves canonical evidence during faster imports.

## Impact

The data-only SavedVariables reader. No change to commands, accepted files or formats.
