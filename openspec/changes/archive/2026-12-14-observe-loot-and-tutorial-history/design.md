## Context
Era addresses player rolls by position. Forever identifies a drop within an encounter.

## Goals
Preserve each client's event payload and keep repeated snapshots quiet for incremental changes.

## Decisions
Use existing history records and compare nested Forever roll data with tCompare. Retain the full refresh on Era. Traverse flagged IDs in numeric order. Load only the tagged bootstrap.

## Risks
Live callback timing and Era tutorial ordering remain unmeasured.

## Non-Goals
Live timing calibration and unsupported reward return values remain under #545 and #547.
