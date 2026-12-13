## Context

Stock dialogs check state after calling engine actions. Typed defaults can make a test pass with stale state.

## Goals / Non-Goals

Support repair mode, death and tutorial transitions and reuse the stock Escape registry. Live timing and map distance remain outside this inventory pass (#547).

## Decisions

Keep repair mode on the vendor and tutorial flags per simulated client. Separate release suppression from corpse recovery. Share revival cleanup between offers, corpse retrieval and self-resurrection. Load the Forever Escape registry last to avoid bootstrap handlers.

## Risks / Trade-offs

Location fixtures supply reachable corpses. A missing release timer means untimed death. No timer automates a player action. Live return values and timing need evidence before promotion to measured behavior.
