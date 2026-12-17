## Why

Forever gamepad callbacks have many shared methods. Missing nested module imports also prevented the local UI loader from resolving target bars.

## What Changes

Model page selection, storage, buttons, override bars and radial flyouts. Resolve nested relative imports from successful local exports and keep gamepad startup separate.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` adds Forever gamepad controls and nested local dependencies at Level 9.

## Impact

Offline harness, inventory, portable bundle and targeted tests. No in-game changes.
