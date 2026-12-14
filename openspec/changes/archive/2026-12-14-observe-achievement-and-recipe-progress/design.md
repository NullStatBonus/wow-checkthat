## Context
The clients use different tracking stores and criterion payloads. Locale helpers share normalization and calendar providers.

## Goals
Observe personal progress and support reproducible locale tests.

## Decisions
Require two available achievement snapshots. Match records by ID, coalesce criteria refreshes and retain account credit. Require explicit recipe learning. Limit locale rules to documented shapes and supported text and date subsets.

## Risks
Event timing is simulated. Native locale data can vary by client build.

## Non-Goals
Full internationalization and binary sort keys remain under #547. Live event calibration remains under #545.
