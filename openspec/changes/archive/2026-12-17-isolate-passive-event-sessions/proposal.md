# Proposal

## Why

A prior callback can look like fresh evidence after a player restarts the passive listener. Registration failures disappear on reload (#981).

## What Changes

- Keep a separate summary of the latest opt-in window for each build.
- Report failed registrations, observed signatures, quiet listeners, dropped samples and related UI event counts.
- Preserve the existing cumulative report.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `client-probe` gains single-session diagnostics.

## Impact

CTProbe saved data, coverage CLI, regression tests and maintainer instructions. No changes to the shipped addon.
