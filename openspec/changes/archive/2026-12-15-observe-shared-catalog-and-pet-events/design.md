## Context
Both pins document these events. Era has measured catalog reads.

## Goals
Reuse the existing state providers and queue removal path.

## Decisions
Compare explicit tree values only for the same pet GUID. Observe queue removal independently of joining.

## Risks
Live timing remains unmeasured.

## Non-Goals
No new UI activation or finder access. Remaining events stay under #545.
