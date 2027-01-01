# PaintCheck

Demonstrates how the [browser preview](../../docs/visual-setup.md#optional-browser-review) renders gradients, backdrops, image colors, plain edit boxes, and Classic Era vs WoW Forever text shadows.

The test runs at default offline level 11: run `ct setup --ui-source` once ([Run Blizzard's own UI Lua](../../docs/offline-and-recordings.md#run-blizzards-own-ui-lua-optional)), or set `CT_TEST_LEVEL=9`.

```sh
ct test examples/PaintCheck --render build/paint
```

Open `build/paint/index.html` locally and compare **Classic Era** against **WoW Forever**:

- **Gradient texture (`SetGradient`):** Renders the horizontal/vertical color gradient over its base texture.
- **Backdrops (`SetBackdrop`):** The upper panel has a dark blue background inside a gold border. The lower panel has only a dark red background, and its empty border pieces draw nothing.
- **Image colors (`SetVertexColor`):** The same white image appears once in green and once in gold.
- **Plain `EditBox`:** An `EditBox` created without an `Input` or `SearchBox` template shows only the addon's own textures (no synthetic input-box chrome).
- **Text shadows:**
  - Common game fonts (`GameFontNormal`, `GameTooltipText`, `QuestTitleFont`, etc.) use their measured shadow (or none).
  - Font strings created with a custom font object or explicit `SetShadowColor`/`SetShadowOffset` draw that shadow.
  - On **Classic Era**, a font string configured with only `SetFont` and no font object renders **no shadow**, matching the live Era client (even though `GetShadowColor` returns what was set).

To compare the preview directly with live WoW, copy `examples/PaintCheck` into `Interface/AddOns/` and log in—the panel appears in the center of the screen after login.
