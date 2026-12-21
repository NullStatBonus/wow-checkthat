## Why

The import prompt leaves a large gap below its actions. A long plan scrolls inside a short paste box even after the player enlarges the window.

## What Changes

- Give the paste control the remaining height below Choose a plan.
- Keep the current draft and validation behavior when the prompt changes size.
- Preserve import with an earlier private copy of LibThatThat minor 17.

## Capabilities

### Modified Capabilities

- `test-runner-ux` — fit the existing import controls to the prompt.

## Impact

CheckThat/Debug/Export.lua passes a height budget through the existing presentation API. No plan, command, saved data or agent contract changes.
