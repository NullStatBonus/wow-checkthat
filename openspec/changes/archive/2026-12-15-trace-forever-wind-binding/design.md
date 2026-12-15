## Context
Both client snapshots list the function. Only Forever Bindings_Camelot.xml supplies a matching call.

## Goals
Detect requests in addon code without enabling the hidden debug menu.

## Decisions
Use the existing request trace and preserve missing-call diagnostics for absent fixtures or wrong arity.

## Risks
Binding presence does not establish client permissions.

## Non-Goals
Live availability and Era behavior remain under #494 and #547.
