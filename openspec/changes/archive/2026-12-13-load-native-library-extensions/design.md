## Context

Blizzard scripts capture Lua library functions when they load. The previous defaults arrived later.

## Goals / Non-Goals

Use the existing level 9 library installer. The remaining runtime gaps, including frozen tables, stay under #547.

## Decisions

Bind methods only where the client census lists them. Reuse string, math and table helpers. Restore the host library and module cache after loading the allocator. Follow the pinned Forever API definitions for sparse keys and unordered removal.

## Risks / Trade-offs

The library tables are shared with the host process. Test that the allocator stays private. Legacy string aliases use compatible Lua functions without live measurements.
