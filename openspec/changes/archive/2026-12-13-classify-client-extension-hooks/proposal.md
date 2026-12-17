## Why
An unset chat alias appears missing. Inherited empty callbacks appear as missing behavior and direct calls can escape confidence accounting.

## What Changes
Verify callback identity, track direct calls and recognize the chat alias through its accessors.

## Capabilities
### Modified Capabilities
- `offline-entry-runner` distinguishes empty extension points from behavior.

## Impact
Offline runner, coverage reporting and generated client metadata.
