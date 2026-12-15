## Context
The runner holds an installation map for each client load.

## Goals
Let authors check an exact name inside their test.

## Decisions
Read the current map on each call. Keep source-dependent tests opt-in.

## Risks
An addon can replace a helper after installation. Authors must assert behavior separately.

## Non-Goals
Pin validation stays in the preparation tool (#848). No live fidelity claim.
