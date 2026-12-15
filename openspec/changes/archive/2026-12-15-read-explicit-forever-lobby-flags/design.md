## Context
Forever mode-specific callers query three independent flags.

## Goals
Test each flag without enabling a mode.

## Decisions
Reuse party validation. Report missing fields as unresolved.

## Risks
Only caller shapes are known. Clearing fast login alone is a simulation assumption.

## Non-Goals
Mode activation, matchmaking membership and server outcomes remain outside this change under #547.
