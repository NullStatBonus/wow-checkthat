## Context
Camelot admits companion and covenant toast Lua. Era uses separate talent handlers for pets and players.

## Goals
Use pinned stock providers and cover native dependencies without enabling unavailable services.

## Decisions
Keep stock exports in the loader during initialization. Use existing trait, inventory and character fixtures for reads. Record requests separately from server results.

## Risks
Region state cannot verify rendering. Explicit fixtures do not show that a live account can access a service.

## Non-Goals
Remaining callback, native and source gaps stay under #545, #547 and #753.
