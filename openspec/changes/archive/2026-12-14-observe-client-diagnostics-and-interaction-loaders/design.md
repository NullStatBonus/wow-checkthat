## Context
Diagnostic delivery can be tested independently of the live client conditions that cause it.

## Goals
Verify callback arguments, preserve pinned ownership and keep script requests inert.

## Decisions
Validate inbound messages, segregate their coverage and derive trainer refresh from the selected spell. Keep request traces session-local.

## Risks
Historical talent callers cannot prove live failure timing. Panel registration does not establish feature availability.

## Non-Goals
Track remaining service, event and source gaps in #547, #545 and #753. Child frame level calculation is separate under #860.
