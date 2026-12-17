## Why

An addon that registers a Forever tooltip pre-call fails to load offline. Era reports an idle player through the deprecated cast APIs during active casts. Both failures reproduced in an isolated addon (#554, #556).

## What Changes

Deliver item and line callbacks in client order. Route the Era fallback functions through the player unit APIs. Test the two paths independently and together.

## Capabilities

### Modified Capabilities

- offline-entry-runner

## Impact

Fake client, simulator tests and author documentation. No new plan fields, addon version or required player actions.
