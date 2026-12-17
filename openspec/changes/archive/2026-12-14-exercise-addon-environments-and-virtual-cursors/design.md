## Context
Client censuses list the environment and debugging APIs. The Soulbinds panel looks up a conduit using a virtual cursor identity.

## Goals
Preserve call results, restore scope after errors and isolate local service attempts from inventory and server state.

## Decisions
Restrict environment replacement to addon Lua closures and reject protected environments. Keep the diagnostic switch in memory. Resolve a unique virtual ID from configured conduits. Check archaeology selection, available fragments, kiosk pending state and idle lobby eligibility before recording requests.

## Risks
The logging default, cursor tuple and service outcomes lack live calibration. The model does not reproduce native taint.

## Non-Goals
No host environment changes, file logging, queue entry, housing reset or resource consumption. Further evidence remains under #547.
