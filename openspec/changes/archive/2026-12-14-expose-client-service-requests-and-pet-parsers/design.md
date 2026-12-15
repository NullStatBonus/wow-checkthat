## Context

The client inventories identify calls that lack live observations.

## Goals

Preserve the distinction between attempting a call and receiving a service response.

## Decisions

Use local traces for telemetry, authorization and specialization requests. Read explicit snapshots for native state. Publish the original pet parser functions with their shared private environment.

## Risks

Login-only callers do not prove world availability. Budget reads do not reproduce execution limits.

## Non-Goals

No network requests, account changes or new matchmaking access. Remaining contracts and loader work stay under #547 and #753.
