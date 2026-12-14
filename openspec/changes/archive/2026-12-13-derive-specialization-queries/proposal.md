## Why

Character stats and applicant rows depend on specialization roles. Four global queries still return nothing despite available talent and client data (#795).

## What Changes

Reuse the selected client's talent tabs, measured specialization records and role enums.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` resolves specialization names and role queries by ID and role enums by index.

## Impact

Both level 9 clients. Existing talent fixtures and captures require no changes.
