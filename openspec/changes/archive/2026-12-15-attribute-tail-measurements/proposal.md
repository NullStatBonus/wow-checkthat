## Why
A namespace helper that directly returns the weekly reset query lost its daily reset measurement on both clients. This let the current measurement gate pass with stale or unknown data.

## What Changes
Trace measured calls through model and Blizzard helpers to the named addon namespace function or method used by a test.

## Impact
Measurement reports and opt-in gates for #494 and #567.
