## Context
The client censuses list caller and spectator APIs. The event manifests specify the housing payloads.

## Goals
Keep caller state local and distinguish incoming data from service actions.

## Decisions
Use weak function keys for relinquished access. Report unknown secure value provenance through the default path. Reuse existing service operations and reset the housing fixture.

## Risks
Function identity approximates native access lifetime. The Era spectator idle result is unmeasured. Offline housing callbacks do not prove service availability.

## Non-Goals
No live service activation, privilege grants or native taint reproduction (#545, #547).
