## Why
An injected event with an undocumented payload or wrong argument types could earn HIGH confidence on both clients (#953).

## What Changes
Track payload assumptions when addon callbacks receive injections. Keep listener outcomes independent of simulator fidelity.

## Impact
Level 9 test and plan verification reports use existing chosenDefaults fields.
