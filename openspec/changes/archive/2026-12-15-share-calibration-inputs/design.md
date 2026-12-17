## Context
Each calibration suite starts in a clean process and previously decoded all clients and probe groups.

## Goals
Reduce execution time while preserving independent runs, precision and build provenance.

## Decisions
Split by group only for runs with more calibration files than workers. Compare each decoded part with the source and fail on differences. Use a temporary directory scoped to the run. Clear inherited input paths before starting workers. Keep explicit fixtures independent.

## Risks
Re-encoding can round numbers. The strict comparison runs before any group is used. Automatic concurrency stays capped at eight and explicit job settings still take precedence.

## Non-Goals
No persistent cache, evidence changes or reduction of the replay set (#494). Character suite memory remains tracked in #845.
