## Decisions

Reuse the bundled Lua lexer to skip comments and strings. Track blocks until the handler ends and exclude nested functions. Match the first command word to the existing plan scan. Preserve legacy cmd extraction.

## Non-Goals

No execution of addon source or inference from arbitrary patterns. Unknown inventories remain errors.
