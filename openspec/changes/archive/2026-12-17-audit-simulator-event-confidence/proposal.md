## Why

Simulator callbacks bypassed the level 9 listener payload audit (#956). A soft interaction with no previous GUID could earn HIGH confidence despite missing evidence.

## What Changes

Apply the existing argument checks to simulator callbacks and report invalid counts.

## Impact

The confidence report can flag more assumptions. No changes to trigger behavior, plan syntax or event sequence credit.
