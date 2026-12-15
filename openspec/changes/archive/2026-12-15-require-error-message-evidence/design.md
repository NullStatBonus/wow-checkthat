## Decisions
Keep the legacy full-error comparison. Before recording a successful check label, skip leading Lua source locations, including nested errors from entry calls. Stop at the standard traceback header. Preserve the original error value for callers.

## Non-Goals
Do not guess the meaning of arbitrary custom diagnostic formats. A nil expected text still accepts any error.
