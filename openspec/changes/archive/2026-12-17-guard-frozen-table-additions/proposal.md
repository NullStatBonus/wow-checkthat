## Why

An addon could add a key to a frozen plain table and remove it before the audit. The simulator silently accepted that sequence despite independent Era evidence (#869).

## What Changes

Reject ordinary assignments to missing keys on frozen plain tables at level 9. Preserve the visible table identity and release guards when restoring the client.

## Impact

Both simulated clients report the error at the attempted write. Confidence still identifies the incomplete freeze contract.
