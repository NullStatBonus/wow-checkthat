## Why

An addon can call a generated social control without changing a panel, queue or selection. Stage 2 issues #547, #695 and #706 require observable behavior in both simulator modes.

## What Changes

- Connect panel visibility and social callbacks to client state and template controls.
- Add optional Forever social settings to character fixtures and emit status changes.
- Model queue, roster, contact, recruitment and raid controls from local client sources.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` gains level 9 social interactions.

## Impact

Harness, bundle, focused tests, inventory attribution and fixture documentation. No addon, version or plan format changes.
