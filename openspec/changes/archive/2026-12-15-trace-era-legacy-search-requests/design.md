## Context
The historical raid browser supplies call signatures. Era CTProbe reports both finders disabled.

## Goals
Check addon requests using the existing browse selection without generating successful replies.

## Decisions
Require a matching selection and explicit trace flag. Record only well-shaped calls as chosen. Drop the trace on reset and reload.

## Risks
The trace cannot validate native acceptance or column semantics. No events or queue state changes follow it.

## Non-Goals
Enabling disabled features and simulating live matchmaking remain outside #547.
