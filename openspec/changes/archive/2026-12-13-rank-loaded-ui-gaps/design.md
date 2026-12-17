## Context
The source loader already records successful and skipped files during bootstrap. The character model already owns equipped slots.

## Goals / Non-Goals
Use existing evidence for triage. The reports cannot establish runtime execution. Requests do not prove native item effects.

## Decisions
Collect both phases during the existing inventory probe. Reuse the corpus lexer and scope analysis. Count files per category and name. Keep coverage classification unchanged. Append equipped requests to the existing use list.

## Risks / Trade-offs
Calls through aliases or dynamic keys may be missed. Colon syntax alone cannot identify the receiver. Treat results as candidates for source review.
