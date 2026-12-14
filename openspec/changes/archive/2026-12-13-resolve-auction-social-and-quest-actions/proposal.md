## Why

Era auction results ignore sort and page requests. Forever social and auto-accept dialogs lose state. Reviewed empty UI overrides still appear as unresolved work.

## What Changes

Use existing fixture state for auction views, social requests and quest acknowledgements. Recognize documented empty overrides without coverage credit.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` supports auction, social and offer interactions and identifies stock overrides.

## Impact

Offline level 9. Refs #547, #596, #611, #669, #706, #794 and #820.
