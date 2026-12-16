## Decisions
Reuse the same run ID. Deliver the third bag event after the first timer fires and before the second expires. Require a single new report. Check the setting at first load, after a click and after reload. Require both mutations to fail the intended final assertion.

## Non-Goals
The simulated intervals and injected events do not establish native timing (#494).
