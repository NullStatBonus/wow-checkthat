## Context

Era and Forever expose different widget methods. Preserve client lookup and measured answers.

## Goals / Non-Goals

Support state transitions for #643–646. Engine rendering, timing calibration and unresolved native queries remain outside these models under #547.

## Decisions

Use existing per-widget state and run-local fixtures. Keep security flags separate from visibility. Keep unknown native answers classified as gaps.

## Risks / Trade-offs

Inferred transitions can differ from native behavior. Record assumptions separately from measurements.
