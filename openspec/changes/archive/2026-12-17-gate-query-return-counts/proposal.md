## Why
A query can return no values instead of one nil while ordinary equality checks still pass. The comparison that found these regressions in #937 needs to run on later candidates.

## What Changes
Compare current recorded argument samples with the level 9 providers for a fixed set of read-only queries. Require successful replay on each client.

## Impact
Private release verification, offline regression tests and publishing instructions. No new client data collection.
