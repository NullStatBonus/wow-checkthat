## Context
The harness stores camera parameters, item levels and flyout slots. Forever also exposes reroll and splash controls.

## Goals
Reuse current state and preserve level 8 defaults.

## Decisions
Project points with a perspective camera. Refresh the last unit selection and dispatch only function attributes. Compare computed averages and explicit spell knowledge. Record requests without simulating a server response.

## Risks
Projection defaults and event timing need native calibration.

## Non-Goals
Native calibration remains under #547 and #545. The separate equipment slot boolean discrepancy is tracked in #854.
