## Why
A separate probe can load a provider even when an addon test runs without the same environment (#848).

## What Changes
Expose per-load installation checks in level 9 hooks.

## Impact
The author skill can separate source-dependent assertions from packaged runs.
