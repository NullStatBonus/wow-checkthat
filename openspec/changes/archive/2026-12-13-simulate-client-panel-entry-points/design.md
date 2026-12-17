## Context
Client surfaces differ. Error observers must preserve offline failures.

## Goals / Non-Goals
Cover source-backed transitions on both clients. External effects, visuals and unmeasured timing remain under #547.

## Decisions
Initialize the stock error frame on first access. Group by message and stack. Use fixture state for item and scene data. Reject executable dump expressions in both modes.

## Risks / Trade-offs
Fixtures can miss server behavior. Keep unknowns explicit and check inventory losses for each client and source mode.
