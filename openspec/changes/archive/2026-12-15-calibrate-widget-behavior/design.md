## Context
Saved probes capture individual runs with variable timing and layout.

## Goals
Check callback order, request frame counts, tooltip shape and dialog state independently of simulated providers.

## Decisions
Read the pinned observation before running addon code. Require one matching sample. Schedule animation boundaries with cancellable virtual timers. Reuse popup sizing.

## Risks
The first non-looping animation finished immediately on both clients. Frame counts can vary with cache state.

## Non-Goals
Exact geometry, physical input and elapsed live time remain under #494.
