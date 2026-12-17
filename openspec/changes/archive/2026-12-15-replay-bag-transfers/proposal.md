## Why
Queued bag events exposed the final cursor state too early. The bank model lacked a direct comparison with retained observations.

## What Changes
Check complete moves, bank events and storage queries on both clients. Preserve cursor reads during queued bag callbacks.

## Impact
Level 9 offline events and candidate calibration.
