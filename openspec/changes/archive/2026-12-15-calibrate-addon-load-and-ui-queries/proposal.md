## Why
Addon load, gossip, atlas and map calls could diverge from captured behavior without failing candidate verification.

## What Changes
Replay H12, I13, M13 and M17 on both clients. Correct prelogin restrictions, map fields and return counts. Support explicit atlas misses.

## Impact
Level 9 harness, calibration requirements and author guidance. Earlier levels keep their behavior.
