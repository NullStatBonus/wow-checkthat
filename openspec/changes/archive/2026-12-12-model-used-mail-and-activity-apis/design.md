## Context

Failed or stale transfers must leave the original item available.

## Goals / Non-Goals

Address #588 through #593. All mail is local fixture data. Server delivery is outside the simulator.

## Decisions

Stage all stack changes before crediting a bag. Recheck the source record after simulated latency. Preserve sparse attachment indices. Keep mail and loot claims with bag and cash state across same-character reloads.

## Risks / Trade-offs

Client UI code specifies shapes. Fixture values supply server data. Event timing remains simulated.
