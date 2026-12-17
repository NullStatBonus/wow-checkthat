## Context

Packaged scroll boxes used a flat layout path that missed view callbacks.

## Goals / Non-Goals

Support provider changes and range updates with fixture data. Leave live rendering, voice and targeting evidence to #547, #740 and #631.

## Decisions

Delegate visible lookups to views, keep legacy flat factories and reuse frame pools. Limit objective tracker modules to Forever.

## Risks / Trade-offs

Inherited paths can amplify coverage counts. Compare both inventories separately and exercise public bindings with both source configurations.
