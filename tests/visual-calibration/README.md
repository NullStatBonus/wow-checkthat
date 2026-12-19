# Visual calibration fixture

Developer-only addon. Keep this fixture out of a release package. It measures ordinary native UI behavior independently of the browser. It has no dependencies and never calls CTProbe.

## Offline reference

From the source checkout, run both clients in parallel. The fixture and comparison scripts are excluded from the toolkit ZIP.

```sh
ct test tests/visual-calibration --client era --strict --render build/visual-calibration-era --format json > build/visual-calibration-era.json &
era=$!
ct test tests/visual-calibration --client forever --strict --render build/visual-calibration-forever --format json > build/visual-calibration-forever.json &
forever=$!
wait "$era" && wait "$forever"
```

Keep both the `ready` scene and the report's `outputs` entry. It records the build, viewport, physical size, effective scale, frame rectangles in bottom-left UI coordinates, levels, alpha, mouse state, hit insets and atlas UVs. The direct offline click test verifies the recorder, independently of browser hit testing.

With [Playwright installed](../../docs/visual-setup.md), run `node tools/visual-tests/browser.cjs --client era` and `node tools/visual-tests/browser.cjs --client forever` in parallel. These replay six Era positions and seven Forever positions. Chromium clicks the rendered panel. The test reads the visible receiver after each click and checks the saved input sequence. It needs no screenshots, game client or art files. This checks hit routing only.

## One native batch per client

Extract `VisualCalibration.zip` into each client's `Interface/AddOns` folder, or copy only `Core.lua` and both TOC files into `Interface/AddOns/VisualCalibration`. Enable the fixture. Keep your usual display settings. Start out of combat with the panel area clear of other windows. Type `/ctvisualcal` once to start a fresh batch. It replaces the previous fixture batch and opens the panel.

1. Capture the panel before any clicks.
2. Click the center of each button in rows 1–4, in order.
3. Click about eight screen pixels inside the left edge of the row 5 button, then click its center.
4. Capture the panel again. Use `/reload` to save the batch.

Save two distinct PNGs at their original pixel size. Include the full black border and bottom row of samples. A small margin around the panel is fine. Keep `WTF/Account/<account>/SavedVariables/VisualCalibration.lua` separately for Era and Forever. The fixture table contains no character or realm names. The screenshots should omit other UI with personal information.

Expected reference IDs are `plain`, `level-high`, `passive-low`, an observed alpha-zero hit, `inset-low`, `inset-high`. Keep a missing click or different ID unchanged. The fixture records the locale, font width, atlas coordinates, scroll offset, available tab template and frame strata. These samples need no clicks.

Both presets use 5120 × 1440. The [Era 71313 capture](../../docs/contracts.md#era-panel-calibration) used scale 0.90. The [Forever 71542 capture](../../docs/contracts.md#forever-panel-calibration) used scale 0.64. For a native comparison, keep the recorded display settings and load matching Blizzard UI source. Compare the screenshots in physical pixels and map the saved cursor positions into the scene with a top-left origin. Label cross-build results explicitly. Do not promote them to same-build measurements.

## Compare the saved batch

Run this from the checkout with [Playwright and Chromium](../../docs/visual-setup.md) available to Node. Set the matching Blizzard UI source as described in [the setup guide](../../docs/visual-setup.md). Choose a new private output directory for each batch. For Forever use `--client forever` and that client's files.

```sh
.venv/bin/python tools/visual-tests/calibrate.py --client era \
  --saved /private/path/VisualCalibration.lua \
  --before /private/path/before.png --after /private/path/after.png \
  --art /private/path/extracted --out build/era-panel
```

Use `--wow /path/to/World-of-Warcraft` for a [matching installation](../../docs/addon-tests.md) or omit media options to diagnose input alone. Keep each PNG below 16 MiB, 8192 × 4320 and 16 million pixels. A clipped, hidden or ambiguous panel border stops the comparison. The tool never changes the originals.

Open `compare.html` and select **Before clicks** or **After clicks**. Use **Show overlay** and drag the divider or use the arrow keys. Only panel pixels enter the comparison. Confirm the screenshots are in the correct order. Check the tab, clipped label, scroll text, arrow and stacking samples. Review full-scene warnings before relying on any visual match.

The tool reads the saved file as data, reproduces the display settings, clicks in Chromium and replays the recorded browser input in Lua. It keeps repeated clicks in order. `measurements.json` lists receiver IDs, positions, UI widths and limitations. Exit 0 means all six positions were covered and click delivery matched. Exit 1 indicates a different receiver. Exit 2 means the batch or replay could not be verified. Exit 3 indicates missing positions or a different build, interface or locale. No exit code certifies pixel parity. Keep the entire output private.
