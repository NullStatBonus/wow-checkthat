## Context

The simulated guild UI shares the Communities frame. Anonymous scroll children and inline scripts need explicit construction.

## Goals / Non-Goals

Model local control and state transitions for #706, #665 and #731. The separate Classic roster refresh (GuildStatus_Update) remains under #706. Live permissions, purchase settlement, visual rendering and server delivery stay outside offline assertions (#547).

## Decisions

Create panel children on first use. Preserve native methods when UI source provides them. Read permissions from the selected rank and move records with the rank. Keep bank price unknown without a fixture. Preserve the other preference when a caller passes zero.

## Risks / Trade-offs

Synthetic data can exercise branching without establishing live values. Use per-client tests for divergent controls and report remaining defaults.
