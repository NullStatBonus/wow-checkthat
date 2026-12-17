## Context
The client manifests identify the vehicle APIs. Both event contracts specify a pet GUID.

## Goals
Let addons inspect configured power and resolve new pets during callbacks.

## Decisions
Store only the latest finite request. Compare collected IDs after the first journal snapshot.

## Risks
Live power ranges, acquisition timing and alert visibility are unverified.

## Non-Goals
No input automation, power changes or stock UI replacement (#545, #547, #753).
