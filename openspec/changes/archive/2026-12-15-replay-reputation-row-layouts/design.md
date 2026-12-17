## Decisions
Use the template choices and spacing from the pinned Camelot source. Derive the initial visible row count from row types, never the captured frame count. Keep the loaded source implementation. Replace only the standalone eager layout when the list mixin is ready (#901).

Preserve valid readings on retry. Keep failed loot observations until a complete window replaces them. Resolve class IDs using GetClassInfo.

## Non-Goals
Live capture is tracked in #900. No native load experiments (#844).
