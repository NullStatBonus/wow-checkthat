## Context
Both catalogs expose housing contracts. The captured clients do not establish live service access.

## Goals
Test existing local services through their public APIs and preserve the disabled default.

## Decisions
Compare availability queries across snapshots. Identify storage entries with the existing variant key. Keep blueprint operations on clients exposing that provider.

## Risks
Simulated service results cannot establish live availability or permissions.

## Non-Goals
Live calibration stays in #494. Remaining catalog triage stays in #877.
