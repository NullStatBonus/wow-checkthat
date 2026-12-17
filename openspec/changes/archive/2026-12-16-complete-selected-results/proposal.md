## Why
The verifier asks for manual closure even when every selected card has a result (#927).

## What Changes
- Use the selected verdicts to determine completion independently of closing the run.
- Keep the result and the evidence checks independent of completion.

## Impact
Run labels, offline reporting, drift checks, verification, fact replay and player handoff. No format changes.
