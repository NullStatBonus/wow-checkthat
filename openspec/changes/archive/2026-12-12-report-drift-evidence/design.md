# Design
## Context
A historical agreement score counts partial as pass. The score cannot establish complete evidence.
## Goals / Non-Goals
Bind comparisons to the expected client, addon, version, compiled plan and census build. Scenario coverage belongs to #492 and calibration to #494.
## Decisions
Preserve the legacy score and strict flag. Add an explicit gate that requires every predicted step to agree with a finished attempt with required evidence. Exclude stale samples and expose reasons. Prefer attempt build over run build across reloads.
## Risks / Trade-offs
Manual observations and older records without required outcomes remain available for review but cannot establish automatic verification. A newer build requires census refresh.
