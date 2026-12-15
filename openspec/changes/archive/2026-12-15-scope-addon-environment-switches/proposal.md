## Why
A scoped addon function always saw global state through the environment API. The source check also treated stock files as addon files.

## What Changes
Allow the scoped caller to inspect and switch its environment. Exclude stock files from addon-only inspection and switching.

## Capabilities
### Modified Capabilities
- offline-entry-runner

## Impact
Level 9 addon closures on Era and Forever.
