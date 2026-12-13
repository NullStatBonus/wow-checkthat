## Why
Both clients abort voice window initialization when the chat edit box has no prompt (#782).

## What Changes
Connect the named font string before late source scripts run and bind the voice window event script.

## Capabilities
### Modified Capabilities
- `offline-entry-runner` handles transcription state changes on the stock window.

## Impact
Level 9 chat controls and source initialization. No live audio or network operations.
