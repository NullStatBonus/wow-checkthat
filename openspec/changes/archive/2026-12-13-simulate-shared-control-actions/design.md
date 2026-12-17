## Context
The generic clear model used a different store from frame attributes. Source-loaded party and controller callbacks can capture isolated services.

## Goals / Non-Goals
Use current state for both offline modes. Preserve measured template creation restrictions. Track remaining native, rendering and server gaps in #547, #702, #737 and #746.

## Decisions
Share the roster store across role representations. Use explicit client name rules. Clear attributes without re-entering the dispatch handler. Restrict ping icon initialization to known children. Keep prompt factories with the active event registry. Reject zero-size page fillers.

## Risks / Trade-offs
The boolean for an absent attribute and delivery of native controller input lack direct measurements. A checkbox passing a boolean to an enum API does not prove persistence.
