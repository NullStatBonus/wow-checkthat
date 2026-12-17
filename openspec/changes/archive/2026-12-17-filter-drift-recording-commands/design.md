## Decisions
Keep the first eligible command per API on each client. Preserve explicit zero-argument calls and literal Unicode. Skip arguments lost by the recorder, unsupported numeric notation, widget methods and actions.

## Non-Goals
No new probe permissions or per-step attribution. A command identifies an observed call on a client and cannot establish the cause of a mismatch.
