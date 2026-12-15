## Why
Addons miss unit transitions, chat layout changes and failure callbacks in offline scenarios.

## What Changes
Use existing level 9 providers to deliver unit, encounter, chat and failed action events.

## Capabilities
### Modified Capabilities
- `offline-entry-runner` delivers transitions and failed actions from explicit fixture state.
- `scenario-coverage` records these callbacks through the observer addon.

## Impact
Level 9 fixtures, focused tests, event observations and author guidance change.
