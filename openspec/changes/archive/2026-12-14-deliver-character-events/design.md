## Context
State getters and Blizzard listeners already exist.
## Goals
Deliver transitions through the shared event dispatcher.
## Decisions
Use catalog payloads, stable member identity and cast GUIDs.
## Risks
Live timing remains unmeasured.
## Non-Goals
Other callbacks remain under #545.
