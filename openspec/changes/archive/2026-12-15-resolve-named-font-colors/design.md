## Context
Era and Forever store different RGB values for NORMAL_FONT_COLOR. Both use named tags in localized text.

## Goals
Refresh named colors through the existing font method and preserve the original text.

## Decisions
Share the palette lookup with C_UIColor.GetColors. Require a matching measured code and color. Keep quality indices separate.

## Risks
Refresh timing is inferred from the stock scrolling message frame. RGB snapshots do not test final rendering.

## Non-Goals
Live visual confirmation remains under #496.
