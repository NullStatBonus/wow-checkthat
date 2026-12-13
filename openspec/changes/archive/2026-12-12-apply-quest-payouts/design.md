## Context

The questgiver and log can hold different parts of the reward. Replay reconstructs the starting state, so runtime changes need restoration before addon initialization.

## Goals / Non-Goals

Cover ordinary bag capacity, level rollover, delayed execution, failed retries and same-character reload. Live order, stat deltas and specialized bag restrictions remain outside the modeled payout (#551).

## Decisions

Prefer questgiver fields, then log fields. Use a staged slot map. Commit the full transaction before emitting events, and invalidate repeated queued work when the selected record changes. Restore transaction fields after scenario replay and before addon load. The optional stack field uses the existing item format with revision 2.

## Risks / Trade-offs

An unknown stack limit requires a separate slot. Level thresholds use the existing model. Stat deltas are zero in the absence of modeled stat gains.
