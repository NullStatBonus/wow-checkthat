## Context

Stage 2 (#547) measures active APIs on Classic Era and Forever. Client-specific popup definitions share names but differ in confirmation, hyperlink and edit behavior. Forever reserves four buttons per standard page.

## Goals / Non-Goals

Cover observable state, event ordering and explicit callbacks. Hardware input, private FocusFX initialization, native rendering, real purchases, live social data and protected actions remain outside this batch (#547, #644, #701, #747).

## Decisions

Merge duplicate roster entries before exclusions. Keep the legacy argument coercion in the old autocomplete function. Preserve the UI scripts' global data lookup in the invite tooltip. Defer only the extra listing button on a measured disabled build. Use the simulated money frame for popup amounts. Derive gamepad ranges from the page constants and caller-supplied offsets.

## Risks / Trade-offs

The client can use additional sources and different ranking for autocomplete. Tests use ASCII case folding and a UTF-8 cursor. Invalid slot tests cover the configured standard pages, pet and active stance. These tests cannot establish native storage offsets.
