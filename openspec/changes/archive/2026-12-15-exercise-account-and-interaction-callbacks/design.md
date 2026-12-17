## Context
The same callback can follow an incoming fixture or a local operation.

## Goals
Capture both causes without changing the weighted event denominator.

## Decisions
Use account snapshots for export results, local operations for store changes and existing interaction controls for closes. Keep registration-only gaps visible.

## Risks
A fixture can enable a service unavailable to a live character.

## Non-Goals
Live calibration stays in #494. Remaining catalog triage stays in #877.
