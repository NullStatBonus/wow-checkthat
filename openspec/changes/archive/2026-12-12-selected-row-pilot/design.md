## Context
Scroll position and the selected index do not establish visible text after a reload.
## Goals / Non-Goals
Use native controls and the existing card. Keep automatic plan selection, real observations and anonymized round trips under #496.
## Decisions
Use a four-row viewport and a final selection that requires scrolling. Check state with facts. Keep the appearance verdict manual. Link assertions to plan steps via predicts. Replay both clients.
## Risks / Trade-offs
Rendering, clipping and interaction with other UI cannot be inferred from geometry. A manual failure can coexist with correct state.
