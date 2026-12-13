## Context

Stage 2 inventory tracks packaged and local UI behavior separately (#547).

## Goals / Non-Goals

Cover client-visible helper state. Leave camera measurement, effect data, XML layout and remaining client controls to #643, #644, #701, #560, #747 and #750.

## Decisions

Replace only generated defaults. Preserve client-specific controls. Resolve the source table removal alias through the installed helper so cancelled effects leave the scene.

## Risks / Trade-offs

Fixtures exercise timing and state without proving rendering, sound or native input.
