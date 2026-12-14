## Context
The inventory counts observed callbacks independently from available names.

## Goals
Use existing actions and retain every earlier observation.

## Non-Goals
Live payload and timing verification remain separate from #545.

## Decisions
Flush immediate work after each action and collect the listener output. Keep random rolls distinct from loot rolls. Pin the random result and use an unaffordable merchant item.

## Risks
Later work could change trigger attribution. Check exact action labels in the existing two-client test.
