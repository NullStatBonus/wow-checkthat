## Why
Addon aura walks stop after the first batch. Writes to the returned points list change later queries (#961).

## What Changes
Return a continuation token when the fixture contains another match. Copy nested points on read.

## Impact
Level 9 character queries on both clients. The stock iterator and existing fallback consume the same token.
