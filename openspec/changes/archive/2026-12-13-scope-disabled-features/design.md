## Context

Feature flags can differ even when two clients expose the same names.

## Decisions

Match reviewed workflow paths to an explicit false in the corresponding build capture. Keep uncertain paths active. Retain original classes and compare all names for regressions. Apply stock addon exclusions before reading individual files.

## Non-Goals

No Retail projection or feature implementation. Track full inventory in #547, disabled Club Finder in #651 and UI loading in #706.

## Risks

Profiles can differ. Recalculate from each capture and keep the full census visible.
