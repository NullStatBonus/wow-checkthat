## Context

The two builds use different raid welcome signatures. Some service events have no measured live trigger.

## Goals

Exercise listeners with the matching build payload.

## Decisions

Use state changes for preferences and explicit fixture data for service responses. Preserve stock Lua handlers.

## Risks

A simulated trigger can differ from live timing. Document the evidence boundary.

## Non-Goals

Live calibration remains in #494 and unresolved callbacks remain in #877.
