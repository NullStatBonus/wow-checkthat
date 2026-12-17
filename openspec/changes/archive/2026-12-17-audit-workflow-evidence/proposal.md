## Why

A passing addon test can hide a missed refresh or a dependency on an answer the client never supplied. Maintainers need to distinguish these failures from missing live evidence.

## What Changes

- Add an independent power display regression to both client gates.
- Preserve useful runtime observations for review against the approved scope.
- Audit declared outcomes and their supporting evidence in verification.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `scenario-coverage` — separate execution, offline checks and live agreement for critical workflows.

## Impact

Offline maintainer reports, fixture faults, tests and documentation. No new client behavior.
