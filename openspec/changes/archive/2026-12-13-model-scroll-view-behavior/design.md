## Context

Configured source exposes different objects from the older packaged table fixtures. Both paths need meaningful state checks.

## Goals / Non-Goals

Check registration, event propagation, row reuse, interpolation and selection. Pixel geometry, native input, full factory virtualization and remaining XML dependencies stay outside this change (#503, #531, #547).

## Decisions

Use the existing virtual clock, provider events and client census. Preserve simple table fixtures and exercise complete controls separately. Keep the existing packaged factory layout while testing stride calculations on direct views. Verify method identity and ownership for functions declared inside indented Lua blocks.

## Risks / Trade-offs

A configured callback may mask an error with a path. Assert the valid boundary first and require the failing callback path on Era. Keep the packaged pool helper for compatibility and check the real Forever proxy separately.
