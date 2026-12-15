## Context
A service can return an error while unavailable. Limits data and availability updates have separate event contracts.

## Goals
Keep actual fixture outcomes attributable and avoid granting credit for deferred calls.

## Decisions
Use the existing service models and local query APIs. Keep pending token confirmation separate from the disabled response. Require matching build evidence before deferring recruitment limits.

## Risks
Idle state and synthetic interactions cannot establish live service access.

## Non-Goals
Live calibration remains in #494. Remaining event review stays in #877.
