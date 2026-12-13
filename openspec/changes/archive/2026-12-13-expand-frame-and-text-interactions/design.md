## Context

Blizzard scripts depend on child bindings, state changes and native text operations. A captured function name cannot establish those effects.

## Goals / Non-Goals

Use existing character, bag and mail fixtures. Track remaining native graphics and text metrics in #644, character stat categories in #710, mailbox operations in #730 and loot delivery in #628. Track remaining widget and input behavior in #702 and #736.

## Decisions

Reuse simulated events and widget slots. Use byte offsets with fixed-width visible glyphs. Keep original font setters accessible when mixins override them. Skip GM mail on Era to avoid retrying a single message without advancing. Keep manual looting distinct after automatic loot cleanup.

## Risks / Trade-offs

Real glyph metrics, gamepad focus, server delivery and protection checks need separate evidence. Partial character panes must retain unknowns for missing constants. The simulator cannot validate the complete visual result.
