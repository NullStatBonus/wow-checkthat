## Context

Stage 2 audit #735 found that recording widget actions had inflated simulator coverage.

## Goals / Non-Goals

Address #736. Native rendering, input routing to underlying frames and remaining defaults stay under #547 and #735.

## Decisions

- Keep bounded history on the edit box. Use existing focus, modifiers and keyboard input. Apply inherited XML capacity before load handlers.
- Filter each mouse phase separately. An explicit target cannot establish which frame a pass-through click actually hits.
- Share the all-events marker with the runner. Explicit event queries remain distinct from delivery.
- Scope animation stops to the owning frame. Keep texture pivots as coordinates independent of subsequent vector edits.

## Risks / Trade-offs

UI source supplies signatures and usage. Offline transitions do not establish exact client timing or visual output.
