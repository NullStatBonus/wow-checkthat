## Context

The packaged client has data stores for chat, voice, factions and action bars. Some public events had no listeners and several control methods still returned empty results.

## Goals / Non-Goals

Verify delivery, selection and reuse through the supported UI entry points. Private content, real voice and social connections, automatic startup, native rendering and casting stay outside this simulation under #547, #652, #700, #706, #716 and #729.

## Decisions

Share the existing edit parser so aliases cannot execute pasted code. Keep Era warning slots separate and use Forever message types to select what to clear. Read voice member context at callback time. Require explicit choices before a simulated multicast assignment.

## Risks / Trade-offs

Public warning events do not prove private aura behavior. Friend fixtures assume online-first ordering. Direct refresh calls cannot establish automatic event routing for every panel.
