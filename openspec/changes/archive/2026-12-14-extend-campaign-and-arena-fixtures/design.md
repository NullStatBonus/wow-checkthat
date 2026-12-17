## Context
Client namespaces and active panels differ across the pins.
## Goals
Use existing character and state data and preserve missing replies.
## Decisions
Use explicit filter pairs and copied results. Handle campaign requests only when lore was supplied. Keep pending activity state separate from tracking. Load the stock party pose bootstrap.
## Risks
Native query data cannot establish live access or server timing.
## Non-Goals
Other events, APIs and bootstrap gaps remain under #545, #547 and #753.
