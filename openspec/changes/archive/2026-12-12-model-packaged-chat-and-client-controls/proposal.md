## Why

Packaged level 9 still lacks common chat and control behavior. A configured UI tree can conceal these gaps.

## What Changes

- Share chat state between current and legacy helpers and model client-specific filters.
- Add edit mode presets and Forever bag, assisted combat, spell and resource controls.
- Require the packaged client to meet the three-family coverage threshold.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` covers chat, presets and control state.
- `scenario-coverage` checks packaged high-use answers.

## Impact

Offline fixtures, runner bundle, coverage probes, tests and documentation. No shipped addon or plan format change.
