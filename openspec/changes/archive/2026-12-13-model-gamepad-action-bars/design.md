## Context

Target bars use relative imports from a subdirectory. Standard pages reserve four positions that never receive storage.

## Goals / Non-Goals

Provide deterministic action and page state on Forever. Keep native input, live binding effects, full XML setup and remaining spell callbacks outside this change (#547, #617, #746).

## Decisions

Capture each caller's directory in its importer. Accept only dotted identifier components and resolve from successful TOC exports. Never open files through import. Exclude gamepad entry points that start input handling. Use verified source identities for packaged inheritance (#750).

## Risks / Trade-offs

A wrong shared method affects many buttons. Exercise inherited behavior, storage boundaries, page transitions and flyout replacement in both profiles. Controller and style doubles cannot establish live rendering.
