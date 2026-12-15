## Context
Stock calendar handlers format several error signatures. Auction consumers distinguish request state from result publication.

## Goals
Preserve callback arguments and existing providers across both pins.

## Decisions
Use explicit service failures, existing query queues and stable identity comparisons. Reuse the active battle and linked guild chat scenarios.

## Risks
Query scheduling, guild stream selection and progression transitions are simulated. They cannot establish native timing.

## Non-Goals
Live calibration stays in #494. Remaining catalog review stays in #877.
