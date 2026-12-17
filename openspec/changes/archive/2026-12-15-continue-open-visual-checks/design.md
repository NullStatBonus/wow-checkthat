## Context
Drift skips a pending card with no verdict. Handoff needs to distinguish that card from a missing run.

## Goals
Preserve completed steps and avoid unnecessary player repeats.

## Decisions
Collect unfinished IDs during evidence matching for the census and probe builds. Keep these IDs separate from verdicts. Reopened steps use the existing conflict path. Share guide labels for new and existing runs. Keep pendingSteps optional in the unreleased format 11 report.

## Risks
An export may be older than the active card. Ask the player to check the active run and use the tracker. Keep character names out of the report.

## Non-Goals
Visible clipping still requires a player decision under #496.
