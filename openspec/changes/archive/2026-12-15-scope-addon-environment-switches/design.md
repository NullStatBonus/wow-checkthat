## Context
Both CatalogShop outbound files retain a reference to their previous environment before switching.

## Goals
Expose temporary addon scopes and preserve the outer environment during recursion.

## Decisions
Track active scoped closures. Compare table identity and restore the previous marker and environment on return.

## Risks
Lua tail calls can remove caller information. Debug source names are simulator metadata and do not enforce isolation.

## Non-Goals
No native taint propagation or changes to stock exports (#547, #753).
