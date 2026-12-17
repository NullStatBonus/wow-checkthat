## Why

Both clients had 33 missing StaticPopup helpers. The harness already managed dialog frames, but queueing, timers and many callbacks were disconnected. Packaged backdrop and chat helpers were incomplete, and Forever lacked adventure guide state.

## What Changes

- Extend the existing popup pool with lifecycle, input, layout and clock behavior.
- Import matching client dialog definitions in isolation when source is configured.
- Apply backdrop pieces and chat settings to the offline widgets and expose Forever map offers and journal pages.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` gains level 9 UI behavior and fixture coverage.

## Impact

Simulator, tests and documentation under #547 and #743. No shipped addon or format changes in this batch.
