## Why
Forever tests cannot distinguish player and pet specialization requests. Stale requests can satisfy assertions after reset or reload.

## What Changes
Trace explicit Forever targets and share transient cleanup across reset and reload.

## Impact
Level 9 character snapshots and request tests on both clients. Refs #547 and #870.
