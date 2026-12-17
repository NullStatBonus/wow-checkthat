# Proposal

## Why

The technical inventory cannot distinguish required addon workflows from excluded operator effects. A separate decision is needed for each client build (#974, #984). A coverage formatter regression also prevents refreshing the inventory (#983).

## What Changes

- Restore standard CLI reports alongside the passive event comparison.
- Apply the reviewed scope to the two pinned gap inventories and report unreviewed changes.
- Preserve diagnostic visibility, raw counts and confidence limits for every decision.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `scenario-coverage` reports the support decision independently of technical evidence.

## Impact

Maintainer tooling, tests and documentation only. No addon, plan or release format changes.
