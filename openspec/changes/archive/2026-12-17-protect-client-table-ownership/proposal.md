## Why

Freezing the global environment prevented the runner from restoring hidden globals and caused the next independent test to fail (#959).

## What Changes

Level 9 rejects freezing known client-owned tables before any side effect. Aliases and global replacement retain their own identities.

## Impact

Both clients preserve reload and test isolation. The API stays defaulted.
