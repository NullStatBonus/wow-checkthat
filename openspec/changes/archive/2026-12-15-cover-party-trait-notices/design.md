## Context
Pinned sources specify notification payloads and consumers. Live timing is unknown.

## Goals
Exercise addon responses and preserve client gates.

## Decisions
Compare successive character snapshots. Use explicit inputs for external failures and token status. Count callbacks through registered listeners.

## Risks
Simulated delivery cannot establish service availability or native timing.

## Non-Goals
Live calibration remains in #494. Remaining catalog review stays in #877.
