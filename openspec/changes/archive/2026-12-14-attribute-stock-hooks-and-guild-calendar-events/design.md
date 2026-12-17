## Context
A UI gate may cover only one consumer. GuildNews still reads calendar data.

## Goals
Derive guild notifications from changed data and reuse native UI implementations.

## Decisions
Compare guild event positions and contents. Require exact source, line and empty implementation for callback attribution. Separate supplied loot notices from derived changes.

## Risks
Explicit macro context and client timing remain unmeasured. Disabled mode observations can change.

## Non-Goals
Remaining event, service and source gaps stay under #545, #547 and #753. No macro execution or kiosk session lifecycle.
