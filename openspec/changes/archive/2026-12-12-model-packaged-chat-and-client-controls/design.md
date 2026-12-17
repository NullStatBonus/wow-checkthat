## Context

Stage 2 uses the same frozen client inventory with and without local UI trees.

## Goals / Non-Goals

Close packaged high-use gaps and keep source attribution accurate (#547, #741). Complete channel playback, native rendering and live spell selection remain outside this change (#716, #697, #547).

## Decisions

Share filter registries, dock selection and drafts between chat entry points. Retain independent UI source helpers where available. Read XML controls directly during setup to avoid recording addon use of guessed frames. Compare preset rows against each client tree. Reuse packaged probes to guard the high-use threshold.

## Risks / Trade-offs

Models can miss event ordering and rendering. Verify observable callbacks and keep the full inventory separate from the high-use name count.
