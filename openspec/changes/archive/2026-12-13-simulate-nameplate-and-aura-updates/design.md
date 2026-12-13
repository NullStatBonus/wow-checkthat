## Context

A GUID set cannot detect two occupants exchanging tokens. Configured UI source can bind private copies of the frame options.

## Goals / Non-Goals

Track active units by slot and apply current frame options in both modes. Native event order and rendered aura placement need live comparison in #751. Inventory tracking continues in #547.

## Decisions

Reserve supplied GUIDs before assigning synthetic ones. Release old occupants before attaching replacements. Use the active base mixin when creating frames so CVar changes reach pooled bars. Keep simulator caller inspection available while strict runs hide debug from addons.

## Risks / Trade-offs

Slot order is simulated. Tests cover reassignment and frame state. Visual placement and secure execution remain outside that evidence.
