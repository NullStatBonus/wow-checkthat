## Context
The level 9 client already queues and delivers these events.

## Goals
Observe more addon-used callbacks and check payload counts.

## Decisions
Drive existing actions, distinguish cold and cached item requests and check trigger names independently.

## Risks
A callback count cannot prove live timing or argument values.

## Non-Goals
No changes to provider behavior or client scope. Follow-up event coverage stays in #545.
