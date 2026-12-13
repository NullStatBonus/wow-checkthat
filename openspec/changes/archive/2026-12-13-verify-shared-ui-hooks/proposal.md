## Why
Empty base callbacks appear as unresolved methods on derived controls. Some known hooks also lose their classification when the source loader supplies the function (#784).

## What Changes
Identify reviewed empty control callbacks, generate only matching inherited hook rows and keep hook metadata independent of provider installation.

## Capabilities
### Modified Capabilities
- `offline-entry-runner` recognizes inherited control hooks in both modes.

## Impact
Level 9 runtime default reporting and inventory classification. No additional behavior credit.
