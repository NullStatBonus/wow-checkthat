## Decisions
Reuse the selected callback implementation for untouched Forever manager stubs. Loading StaticPopup.lua wholesale would replace the dialog table and install global handlers. Emit notifications after show and hide work. Keep the original provider attribution.

Defer guild actions only with explicit negative availability evidence. Guild selection can query recipes regardless of the profession column.

## Non-Goals
Live focus rendering and remaining inventory work stay under #547. See #771 and #772.
