# Proposal

## Why

A guarded probe for a missing optional addon or a client-specific API prevents a verified fallback from supporting a plan. #1020 reproduces this on both clients.

## What Changes

Allow a required scenario to name a missing global and the check that verifies its fallback. Preserve raw reads. Validate client data, the installed providers and the observed assertion before crediting a fallback.

## Capabilities

### Modified Capabilities

- `addon-verification` covers scoped fallback evidence in tests and handoffs.

## Impact

Optional scenario manifest fields and offline reports. No plan format, addon or live evidence changes.
