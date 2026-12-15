## Context

The client inventories include services without live observations and indirect references to stock functions.

## Goals

Expose request arguments needed for tests, preserve fixture state and avoid storing report text.

## Decisions

Separate service responses from request traces. Use caller evidence for indexed reads. Identify empty template slots by matching the actual stock function.

## Risks

Historical callers establish tuple order only. Login actions have no modeled server effect.

## Non-Goals

No network activity or account changes. Unverified service and UI contracts remain under #547 and #753.
