## Why
Forever warned again 22 seconds after CheckThat resumed a run (#509).
## What Changes
Observe errors at the client error frame without replacing the global error handler on supported clients.
## Capabilities
### Modified Capabilities
- run-evidence: observe errors through the client display path.
## Impact
Adapter, diagnostics, error capture tests and guides for both clients.

## Follow-up evidence
#512 confirms that the final attempt lacked an offset. #513 covers monitoring during play. RowCheck must record the saved row during reload and measure position before the visual verdict.
