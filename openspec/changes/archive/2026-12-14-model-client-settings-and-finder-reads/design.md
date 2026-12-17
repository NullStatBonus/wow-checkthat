## Context

The census identifies entry points but omits native test flags and queue state.

## Goals

Make recorded inputs explicit and preserve idle behavior.

## Decisions

Reuse the CVar setter, stock tutorial classes and existing finder handlers. Read lobby state independently of matchmaking availability.

## Risks

Fixtures do not establish server timing or availability.

## Non-Goals

Remaining callback, query and loader gaps stay under #545, #547 and #753.
