## Context

Stage 2 inventory #547 uses identical census keys in packaged and local UI source modes.

## Goals / Non-Goals

Cover #731 through #735. Leave native rendering, server timing and remaining default actions to #547 and #681. Keep player builds unchanged.

## Decisions

- Separate client availability from configured data. Use captures for idle baselines and fixtures for alternate states.
- Share the debug bar manager receiver with UI source so that cached height follows changes.
- Require an effect beyond call history for widget action credit. Retain call history for assertions.

## Risks / Trade-offs

Correcting widget counts reduces reported coverage. Compare keys and measured classifications before accepting a drop.
