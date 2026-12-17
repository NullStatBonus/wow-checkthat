## Context

Vanilla uses a size map and Mainline reads the tenth difficulty result. Without sizes, two unknown values compare equal and Mainline selects the first size.

## Goals / Non-Goals

Support the loaded client menus with a shared engine model. Native force handling and arbitrary map lookups remain unverified under #547.

## Decisions

Use the existing party and instance state, separate legacy preferences and the virtual clock. Supply inferred size results only for known legacy IDs. Keep the choice visible to confidence reporting.

## Risks / Trade-offs

The model knows only the active map. Dynamic selection needs a matching instance type and honors any supplied difficulty list. Force does not bypass eligibility.
