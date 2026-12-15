## Context
The harness and coverage tool both read the provider inventory. Testing from the checkout can conceal an omitted file.

## Goals
Require complete, reproducible offline results for the packaged pilot.

## Decisions
Reuse the shared bundle list and the checkout's provenance reader. Compare pilot and seed counts with named cases. Check guide sections against the decoded plan and pilot scenario. Clear developer overrides in child processes.

## Risks
Changes to the pilot scenario, command layout or required checks must update the independent holdouts.

## Non-Goals
Live certification remains separate under #497. Distribution checks track #526 and #538.
