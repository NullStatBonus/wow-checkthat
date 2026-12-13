## Context

Stage 2 (#547) compares packaged controls against Era and Forever UI Lua. The navigation template uses the same field for its font string that the harness used for raw text.

## Goals / Non-Goals

Support state transitions, overflow and control reuse. Native input, gamepad navigation, full XML layout and live animation evidence remain under #547, #644, #701 and #747.

## Decisions

Bind the XML font string when the text key belongs to a button. Dispatch writes through that region. Use the virtual clock to combine pending grid changes. Preserve client-specific map group and combat log scroll behavior.

## Risks / Trade-offs

Simulated font widths can change when overflow starts. Some chat fixtures isolate private state and template callbacks.
