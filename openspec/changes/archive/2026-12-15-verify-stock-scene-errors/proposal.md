## Why
Direct calls to two scene button load methods fail in the pinned Lua on both clients. The late loader on Era swallows the errors.

## What Changes
Preserve the stock functions. Compare direct failures against isolated executions of the source. Report matching failures separately from unresolved dependencies.

## Impact
Pinned level 9 scene buttons and inventory evidence on both clients. No new button scripts.
