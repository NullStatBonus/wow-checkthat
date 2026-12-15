## Decisions

Resolve the client from the selected TOC and validate the corresponding local checkout. Pass its absolute path to the Lua process. Check the observed interface, minimum installed provider count and source errors. Keep the existing default for callers without the flag.

## Non-Goals

The gate cannot establish live client behavior. Helper-specific assertions remain part of the plan hook under #848.
