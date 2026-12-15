## Context
Era documents glyph slots and use. Forever documents rune changes without a type getter.
## Goals
Exercise listeners from explicit state on the matching client.
## Decisions
Require two maps for glyph changes and compare in slot order. Use the existing restriction fixture for both Forever rune events.
## Risks
Ordering and delivery are simulated.
## Non-Goals
No glyph UI activation, missing getter implementation or live timing claims (#545).
