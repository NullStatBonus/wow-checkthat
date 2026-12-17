## Context
The level 9 runner already supports these actions.

## Goals
Observe callbacks through the listening addon in one run per client.

## Non-Goals
Live timing and payload calibration remain under #545.

## Decisions
Collect setup separately and select optional actions by API availability.

## Risks
A later callback could be assigned to another action. Flush immediate work after each action and assert the exact trigger.
