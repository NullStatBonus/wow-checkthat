## Context

Event catalogs describe known events. A scenario needs independent evidence that its addon received them.

## Goals / Non-Goals

Require successful simulated deliveries for declared paths. Leave live ordering and payload calibration to #66 and #494.

## Decisions

Track one prefix per test across reloads. Advance after a successful dispatch to an addon callback. Inspect callback source only for opted-in tests and exclude test helpers. Count target loads only. Keep no payload or unrelated event history. Reject unknown events against each client catalog before running tests.

## Risks / Trade-offs

A shipped library may receive an event without a useful effect. Keep assertion labels mandatory. Dynamically generated handlers without addon source cannot prove delivery through this gate.
