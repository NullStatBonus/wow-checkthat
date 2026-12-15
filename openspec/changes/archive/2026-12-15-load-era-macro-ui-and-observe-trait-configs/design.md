## Context
The Era editor replaces a placeholder on demand. Generic trait configuration queries exist without class loadout actions.

## Goals
Use the real editor XML. Publish only explicit configuration changes and keep client gates.

## Decisions
Use the existing dependency loader for the pinned Classic TOC. Keep the startup inventory unchanged. Compare consecutive maps of complete generic rows. Emit one list callback per changed set.

## Risks
Event timing is inferred. A missing stock TOC retains the metadata-only fallback.

## Non-Goals
Macro readback after editing is tracked in #863. Remaining callbacks and API gaps are tracked in #545 and #547.
