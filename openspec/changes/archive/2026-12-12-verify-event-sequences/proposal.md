## Why

A named assertion can pass even if the simulator never delivered an event to the addon. Critical event paths need evidence of both delivery and effect (#524).

## What Changes

- Allow each client scenario to require an ordered sequence of addon deliveries alongside assertion labels.
- Show remaining events in test failures and verification reports.
- Exercise this rule in example addons and clean seeded controls.

## Capabilities

### Modified Capabilities

- `scenario-coverage` gains optional delivery requirements.

## Impact

The Lua runner and Python tools share matched event names. Existing label lists keep their behavior. No game files change.
