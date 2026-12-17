## Context
Addon tests and offline plan checks can answer the same API.

## Goals
Keep #567 claims attributable to the client build without exposing private records.

## Decisions
Validate each input before combining counters. Check the combined report independently at publication. Keep an empty API map valid for a fully simulated scenario.

## Risks
Invocation totals do not measure live coverage. The publishing guide defines the scope.

## Non-Goals
This change adds no live probes or release automation.
