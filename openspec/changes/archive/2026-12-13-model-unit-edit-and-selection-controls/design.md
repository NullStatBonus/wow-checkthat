## Context

In the proposed batch, the matching UI source supplied 397 of 402 new standalone entries.

## Goals / Non-Goals

Use one provider per behavior. Live validation and further inventory work remain under #547. No source redistribution or automatic network access during normal tests.

## Decisions

For #753, pin commits to census builds and check paths before running UI Lua. Fetch into temporary directories and preserve existing work. Compare named entries against a trusted tree before adding models. Run control tests only when their source is configured.

## Risks / Trade-offs

A loaded provider may still fail when called. Smoke tests cover specific paths. The comparison cannot see redundant changes to an already modeled provider.
