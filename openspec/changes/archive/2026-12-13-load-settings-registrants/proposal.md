## Why
The captured settings registrar retains 15 Era and 20 Forever callbacks after login. The source loader leaves all of them as stubs (#790).

## What Changes
Collect the stock callback functions without replaying login. Check every slot against the reviewed source order before replacing stubs.

## Capabilities
### Modified Capabilities
- `offline-entry-runner` supports explicit stock settings registration in source runs.

## Impact
Level 9 with matching local source. No plan, addon or package format changes.
