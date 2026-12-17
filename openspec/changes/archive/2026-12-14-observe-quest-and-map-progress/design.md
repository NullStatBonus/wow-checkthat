## Context
Quest log indices move. Spell overrides and device lists have stable IDs. The harness can use those IDs to distinguish state changes from reordered records.

## Goals
Report changed objectives, map layers, spells, pet actions and gamepads. Keep character capabilities independently configurable.

## Decisions
Use quest IDs for progress, visible indices for Era hard watches and the existing spell override provider for icon and use callbacks. Keep login independent of connectivity.

## Risks
Hardware defaults and native delivery timing lack live measurements. Query answers reflect seeded state.

## Non-Goals
Other client APIs remain under #547 and additional event paths under #545.
