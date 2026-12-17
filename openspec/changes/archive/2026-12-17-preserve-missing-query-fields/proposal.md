## Why
A Lua caller can count or forward nil results. Level 9 dropped fields on missing unit, aura, item and quest queries (#937).

## What Changes
Preserve the recorded number of empty fields on both client surfaces. Retain explicit false and populated results.

## Impact
Existing offline query providers, tests and contract notes. No new game calls or plan changes.
