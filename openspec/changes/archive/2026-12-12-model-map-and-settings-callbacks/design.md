## Context

A map addon can enable an overlay through a saved setting and create a pin from an event. Counting the frame registration alone gives no evidence of delivery.

## Goals / Non-Goals

Verify the state transition with an XML addon fixture. Visual rendering remains a live check (#496). Built-in CVar catalogs and collision layout remain outside this batch (#547).

## Decisions

Use the existing callback registry and measured canvas scales. Forward ordinary events through WorldMapFrame. Attribute successful provider calls by handler source. Only declared mixes supply pin methods.

## Risks / Trade-offs

The client unregisters a removed provider directly on the frame. Preserve this behavior. Approximate missing zoom levels with zero and require fixture dimensions for placement checks.
