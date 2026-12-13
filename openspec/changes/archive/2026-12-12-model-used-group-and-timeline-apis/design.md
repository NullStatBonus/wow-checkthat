## Context

An addon can retain a duration object while the event it represents changes.

## Goals / Non-Goals

Cover #580 through #583. No live testing before stage 2 implementation is complete.

## Decisions

Use the virtual clock and existing duration implementation. Resolve visibility and sort order from the event snapshot and configured tracks. Return independent copies of caller-owned data.

## Risks / Trade-offs

Source contracts document the queries. Track configuration and server responses need fixtures.
