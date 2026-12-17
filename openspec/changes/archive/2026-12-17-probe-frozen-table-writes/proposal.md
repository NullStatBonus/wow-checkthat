## Why
The existing scratch reading establishes the frozen flag but misses write enforcement (#869).

## What Changes
Combine a manual frozen-table reading with the existing key comparison (#864).

## Impact
One explicit command per client. No automatic collection or changes to existing records for other probes.
