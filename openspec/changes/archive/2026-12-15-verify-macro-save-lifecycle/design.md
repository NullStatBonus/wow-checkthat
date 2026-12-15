## Context
The Era UIParent file declares an empty save function. Blizzard_MacroUI replaces it after loading.

## Goals
Distinguish verified load-on-demand behavior from unknown empty functions.

## Decisions
Run the existing editor probe once during inventory collection. Require an empty source provider, no early load or edit, and the exact replacement and persisted edit. Keep the startup class and provider in the inventory.

## Risks
Verification exercises the fixture and pinned files only. No live client behavior is inferred.

## Non-Goals
Other gaps remain in #547.
