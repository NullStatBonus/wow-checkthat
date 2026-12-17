## Why
Outgoing chat capture cannot establish that an addon receives or filters an incoming message. Direct event injection skips local routing.

## What Changes
Route supplied server messages through existing level 9 providers and separate their coverage contribution.

## Capabilities
### Modified Capabilities
- `offline-entry-runner` accepts incoming messages and checks local eligibility.
- `scenario-coverage` distinguishes events reached only through incoming messages.

## Impact
Offline state fixtures, runner replay, EventProbe, tests and reporting.
