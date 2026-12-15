## Why
The pinned dump handlers had no path to the existing data formatter. Forever tests could not observe three UI requests.

## What Changes
Bind the guarded stock dump command to the offline formatter and record item, quest and subscription requests.

## Capabilities
### Modified Capabilities
- `offline-entry-runner` supports stock data dumps and explicit Forever request traces.

## Impact
Level 9 loader, fixture models, tests and documentation.
