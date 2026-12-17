## Context

Both clients expose appearance methods. The census lists methods independently from feature availability in game.

## Goals / Non-Goals

Model local transitions in #655 through #658. Native rendering, live prices, server eligibility and event timing remain outside this batch under #547.

## Decisions

Use the same source records for equipment, collections and sets. Keep preview, selected and committed choices separate. Preserve the old transmog fixture shape.

## Risks / Trade-offs

Deterministic choices and fixture eligibility can differ from the game. Document inferred behavior separately from measurements.
