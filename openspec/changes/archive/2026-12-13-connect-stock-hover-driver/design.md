## Decisions

Keep timing, screen rectangles and cancellation in Blizzard Lua. Forward handles only when the driver is present. Use existing pointer state and clock updates. Keep scalar scrubbing separate from secret-only scrubbing.

## Non-Goals

Combat authorization, real input, login screens and a packaged copy of the driver (#846).
