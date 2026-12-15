## Context
Vanilla and Camelot bindings call TargetNearest with an optional reverse flag.

## Goals
Exercise both directions across the same eligible unit set.

## Decisions
Reuse distance ordering, identity checks and target events. Apply a hostility filter only for the specialized selectors.

## Risks
Mixed faction selection and tie order are simulator conventions.

## Non-Goals
Native priority and protected execution timing remain open under #547.
