## Why
The ZIP widget check runs a separate test command that could load optional UI source trees in a developer's environment (#540).

## What Changes
Give both archive commands an isolated environment for UI lookup and verify precedence over local settings files.

## Capabilities
### Modified Capabilities
- `addon-verification` keeps packaged checks independent of optional source inputs.

## Impact
Toolkit archive checks, tests and publishing documentation. Ordinary source-backed test runs remain available.
