## Context
The event audit in #545 and #847 found notifications with no mount ID, group numbers or flag unit. Era abandonment skipped the removal callback.

## Goals
Expose these gaps to the existing listener and preserve coverage of previous actions.

## Decisions
Compare mount ownership by ID. Keep the existing Forever quest removal provider. Use documented argument counts for each client and check values after delivery.

## Risks
Input order is deterministic. Real client ordering needs calibration.

## Non-Goals
Live sequencing remains under #545.
