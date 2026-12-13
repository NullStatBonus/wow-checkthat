## Context

Stage 2 issues #594 through #597 cover distinct client data models.

## Goals / Non-Goals

Model supported lookups and query completion. Live server timing and bidding are outside this change.

## Decisions

Use existing state areas, copied records and queued events. Share the 18 auction result positions across clients.

## Risks / Trade-offs

A simulated frame bounds request latency. Fixtures determine result content.
