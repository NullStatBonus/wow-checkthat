## Why

Two-family addon usage still exposes missing UI controls, grid layouts, status changes and client-specific helpers. A callable placeholder can hide both a missing update and incorrect state after reuse.

## What Changes

- Model shared frame layout, snapping, status bars, button state, flyouts and tooltip interaction.
- Connect character displays, quest and loot windows, travel and shared UI helpers to current fixtures.
- Check that empty extension points remain defaults and that control initialization records no addon guesses.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` gains level 9 UI state and callback behavior.

## Impact

Offline models, bundle, tests, documentation and coverage probes. No change to shipped addon files or plan formats.
