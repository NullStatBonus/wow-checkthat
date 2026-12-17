## Context

The existing observer resolves only globals and one table field.

## Goals / Non-Goals

Track reviewed dialog callbacks without implementing empty functions. Other unresolved gaps stay under #547.

## Decisions

Use reviewed dialog and field pairs, require the installed Blizzard provider and test the final function body. Preserve each callback's own path even when dialogs share nop. Unreviewed functions can be placeholders for later loads.

## Risks / Trade-offs

New client definitions require review. An override with behavior fails the empty-body check and remains callable.
