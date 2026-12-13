## Context

The baseline offline RowCheck verification took a median 8.35 seconds in three local runs. It applied nine edits to one file in sequence.

## Goals / Non-Goals

Reduce elapsed time without losing control cases, expected diagnostics or process isolation. Keep live evidence and build calibration separate under #494.

## Decisions

Prepare all fixture copies before launching any mutation process. Run each client and fault pair with one inner worker. Consume results in submission order and verify the result client. Share the CPU limit with addon tests. Explicit worker counts remain available.

## Risks / Trade-offs

Concurrent processes can increase CPU and memory use. Limit automatic concurrency to eight available CPUs and document serial and lower concurrency settings. Keep the fixture directories alive until every worker exits.
