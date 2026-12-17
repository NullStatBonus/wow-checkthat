## Context

The simulator suppressed event registration after source startup. Packaged linear lists ignored template types. Meter rows missed anonymous textures and initial show events.

## Goals / Non-Goals

Exercise stock controls and fixture-driven persistence. Leave native rendering, input, casting and voice delivery to client checks (#594, #504, #604, #652).

## Decisions

Separate startup registration from runtime. Bind row types from XML. Model meter preferences separately from live frame references. Check panel, menu and keybinding transitions in both configurations.

## Risks / Trade-offs

Source callbacks can expose missing controls. Exercise initial, replaced and reopened controls and compare inventories without counting hooks as implementation.
