## Context

Stage 2 issues #617 through #620 cover loader and world interaction gaps.

## Goals / Non-Goals

Make metadata inspection side effect free. Keep existing level 8 behavior. Host profiling and live player actions are out of scope.

## Decisions

Reuse the dependency parser and cached load records. Keep execution errors separate from missing files and disabled addons.

## Risks / Trade-offs

Metadata can establish eligibility but cannot prove that the code will load. Profiling data is supplied by fixtures.
