## Why
Addon tests cannot distinguish session loads, reopen seeded NPC dialogs or receive channel notices and logged addon messages.

## What Changes
Extend level 9 session, interaction, playback and chat state on both Classic clients. Observe delivery through the listener.

## Capabilities
### Modified Capabilities
- offline-entry-runner
- scenario-coverage

## Impact
Fake clients, entry runner, offline documentation and event scenarios.
