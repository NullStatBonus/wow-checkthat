## Why
The Era stock editor probe intercepted edits and passed even though subsequent macro reads returned stale text.

## What Changes
Update the selected account or character macro fixture and check readback after the stock save handler runs.

## Impact
Level 9 fixture edits on both clients and the Era load-on-demand probe. The startup inventory and unconfigured harness stay unchanged.
