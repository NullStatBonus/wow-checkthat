## Why
The Forever binding calls a debug function that the simulator discarded. Tests could not detect a call during combat.

## What Changes
Use the existing opt-in request trace for the zero-argument Forever call.

## Impact
The request limits confidence to PARTIAL. Era retains the unsupported diagnostic.
