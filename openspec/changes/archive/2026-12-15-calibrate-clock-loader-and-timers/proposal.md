## Why
The simulator returned noon while the virtual clock advanced. A breath timer reused its initial value for the start event even when the recorded event differed.

## What Changes
Replay clock, calendar, pet, timer, alpha and loader observations on both clients. Keep realm time and server-local time independent.

## Impact
Level 9 character fixtures, candidate calibration and author guidance.
