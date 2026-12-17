## Context
Serialized color tables lose reference identity. Shared controls depend on their receiver and client-specific mixins.

## Goals / Non-Goals
Preserve state transitions and client differences. Native event timing, live services and display fidelity remain outside this batch (#547, #703, #706, #719, #740).

## Decisions
Rebuild dependent tables from the active palette. Keep overrides in simulator state. Bind generated methods and retain source implementations where they work. Verify inherited methods against both source trees.

## Risks / Trade-offs
Fixtures can test call order and reuse. They cannot establish live service results or native rendering.
