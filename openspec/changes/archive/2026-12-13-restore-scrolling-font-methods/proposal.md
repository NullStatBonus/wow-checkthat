## Why

Late Blizzard mixins left placeholders active in scrolling text, settings lists and tooltip health bars. Missing ScrollChild records also caused a Forever startup error.

## What Changes

Use stock methods over unmodeled mixin defaults. Refresh seven scroll child definitions per client and check template errors during UI setup.

## Capabilities

### Modified Capabilities

- offline-entry-runner

## Impact

Level 9 harness, local UI setup and template data. Refs #811 and #812.
