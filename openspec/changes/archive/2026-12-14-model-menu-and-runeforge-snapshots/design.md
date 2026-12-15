## Context

The inventory includes native calls and dependent UI files that require distinct providers.

## Goals

Keep server state explicit and reuse original callbacks.

## Decisions

Match power lists by item and filter. Use visible menu indices and retain the selected map. Record survey and item requests without contacting services. Resolve the map mixin before its consumers.

## Risks

Supplied fixture ordering and timing have no direct live confirmation.

## Non-Goals

No grants, purchases or item consumption. Remaining contracts and loader gaps stay under #547 and #753.
