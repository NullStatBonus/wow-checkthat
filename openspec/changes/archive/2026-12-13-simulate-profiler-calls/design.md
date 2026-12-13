## Context

Both client trees provide BenchmarkUtil and describe the engine calls in AddOnProfilerDocumentation.

## Goals / Non-Goals

Exercise addon behavior through the stock benchmark loop. Client performance calibration remains outside offline fidelity (#547).

## Decisions

Use the existing virtual clock and sample heap changes at event and return boundaries. Keep an active measurement stack per client. Unwind before raising callback errors. Preserve nil positions through Lua multiple returns.

## Risks / Trade-offs

Heap changes include runner allocations and garbage collection. Time stays fixed unless the simulation advances. Neither metric establishes client performance.
