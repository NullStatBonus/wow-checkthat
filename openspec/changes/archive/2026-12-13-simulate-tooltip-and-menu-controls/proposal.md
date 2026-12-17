## Why

Existing tooltip queries can return data without reaching the visible tooltip. Reused menu regions and help tips can keep earlier callbacks or frame state.

## What Changes

- Connect Forever structured data, callbacks, instance refresh and getter delegates to tooltip controls.
- Check simulated frame restrictions before processing delegated tooltip requests.
- Reset pooled menu and help controls and model glow and border state.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` — level 9 tooltip delivery, control reuse and effects.

## Impact

Changes are confined to offline tools, tests, packaging metadata and documentation.
