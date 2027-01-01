# CheckThat — Browser renderer decisions

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

> **Maintainer design record:** This page records renderer architecture decisions, patch review checks, and calibration notes for CheckThat contributors. Addon authors looking to preview or test their UI should start with [Set up visual testing](visual-setup.md).

## Review status

[CheckThat 1.6.0](https://github.com/NullStatBonus/wow-checkthat/issues/1019) adds optional browser checks to the addon test harness. Issues [#1016](https://github.com/NullStatBonus/wow-checkthat/issues/1016), [#1017](https://github.com/NullStatBonus/wow-checkthat/issues/1017) and [#1018](https://github.com/NullStatBonus/wow-checkthat/issues/1018) cover capture, comparison and live control. The three changes share one scene format. Classify `ct visual` as a maintainer command while the rendering and evidence formats undergo review. Start with [the visual testing guide](visual-setup.md) for a first run or [Optional browser review](visual-setup.md#optional-browser-review) to adapt an existing test.

## Decisions and evidence

| Decision | Evidence and consequence |
| --- | --- |
| Keep visual work explicit | `ct test` works in a terminal without Node, a browser, game files, Pillow or a server. Only `--render`, `--live`, `--replay-input` or the explicit rendered-plan check activates capture. Visual approval stays outside ordinary gates. |
| Use the running Lua client | A mock page could show a working button while the addon fails. Both playback and live input use the same widget data from the test process. The browser owns presentation. Lua owns the scenario, callbacks, timers and assertions. |
| Use events and virtual time | The preview can open, repaint and close without advancing time. Capture assertions, named checkpoints, test exit and failures. Optional interval samples follow completed fake frames and never cause extra ticks. Consecutive unchanged scenes share storage. |
| Reuse harness geometry | A 1920 × 1080 observation returned a 588 × 112 preview on both clients. Use effective scale and convert the vertical axis exactly once. Share the rectangle memo within a snapshot and restore the geometry work count. Derive scroll child placement from the viewport and offset. Flag unresolved anchors and estimated text bounds. |
| Add template coverage narrowly | Both auction tab wrappers were missing even with pinned Blizzard Lua. The previous tab lacked anchors and the new tab's size was zero. Explicit host fixtures supply anchor chains. Visual runs read the two base templates from local XML, with a census fallback. Copy only presentation fields. Do not run embedded template scripts. |
| Resolve art per client and build | Era and Forever have different texture IDs and UV coordinates for the same atlas names. The starting recordings have 1,533 Era and 3,886 Forever entries. Keep local paths, full-install access, caches and rendered art off the network. |
| Check clicks at the pointer | A direct Lua click passed while the report's level 12 navigation button sat behind a level 21 mouse-enabled host. Moving the navigation level assignment to the host mount fixed the simulated click in both clients. Keep this fix in the consuming addon. Wheel eligibility is independent of mouse enablement. |
| Keep recording and approval separate | Offline scenes can be consistent while missing native art. Compare the browser environment, asset hashes, visible control states, checkpoint sequence and pixels. Approval is explicit and installs a complete catalog atomically outside the capture directory. Failure or incomplete evidence blocks approval. Warnings produce incomplete status, even when the images match. |
| Resume the same process | A saved scene loses Lua closures, pooled row bindings and timers. Pause on an explicit label, pass bounded typed events over stdin, and resume the waiting hook. A private file carries replies independently of addon prints. Replay checks the client, build, test and checkpoint and re-evaluates every hit. |
| Require rendered plan evidence | Plan format 2 extends the reviewed card with a target alias, checkpoint, required browser checks and optional center click. Reuse the existing scenario review and match the exact import, client, scenario and card. A missing or incomplete result blocks handoff. |
| Observe actual browser state | Bind the live frame by identity, resolve a unique text child by parent identity, and measure settled DOM text, clipping, centering and hit testing. Compare pixels with the subject temporarily hidden to detect paint. A pointer-transparent cover can still obscure pixels. |
| Keep evidence separate | The default local profile requires applicable media. Use the synthetic profile only for controlled fixtures. Neither establishes native rendering or player input. The optional workflow runs Chromium tests in independent Era and Forever jobs. |

## Review the patch

1. Inspect the lazy command dispatch in `tools/ct.py` and the additive ctx 9 capability in `tools/addon_test.lua`. The ordinary runner skips the observer. The original optional viewer requires no plan migration or in-game dependency. Format 2 rendered-plan metadata requires reader revision 6.
2. Review `tools/visual/capture.lua` with the hooks in `tools/entry_runner.lua`. Trace one label from Lua into a run's ordered steps and zero-based scene index. A widget ID lasts for one load. Reload invalidates old IDs. The Forever replay exposed a changing minimap parent ID for an omitted frame. Export the name of an omitted parent when available and keep numeric links within the scene. A pooled row can display several items with the same widget ID.
3. Check the drawing and evidence limits in `viewer.html` and `compare.cjs`. Keep the viewer local and treat addon strings as data. The inspector carries assumptions alongside the geometry. Only synthetic test assets belong in source control.
4. Review `live.py` with `capture.lua`. The server listens on loopback with a random session URL, checks Host and Origin for input and allows a fixed vocabulary. The URL and recording can expose private test data. A session has a 30-minute limit. Only run trusted addon code.
5. Verify the toolkit bundle. The runtime files in `tools/visual` ship together. The optional browser tests start RowCheck on both clients. They reject seven invalid requests, click the last-row button in Chromium and verify that the selection survives the Lua reload. Run them from a checkout. The toolkit can be installed independently of the pilot.

```sh
.venv/bin/python -m unittest discover -s tools -p 'test_visual*.py'
node tools/visual-tests/browser.cjs
tools/ct test examples/RowCheck --render build/rows --capture-interval 250
make test
make check
make build-toolkit
.venv/bin/python tools/visual-tests/plan.py --client forever --toolkit build/toolkit/ct-test-plan/ct
```

Use the original harness assertions as the control. Run once without visual options. Use temporary baselines for seeded defects. In the pilot, check the selected row before and after the delayed event, one redraw, no model refresh and the same selected item. These are independent of screenshot approval.

## Remaining calibration

Maintainers can [compare a saved game batch](https://github.com/NullStatBonus/wow-checkthat/blob/main/tests/visual-calibration/README.md#compare-the-saved-batch) in the source checkout. The developer fixture runs without CTProbe. The fixture records panel geometry and click targets. Keep the two screenshots and saved data for each client private.

- The [Forever calibration](contracts.md#forever-panel-calibration) matched all seven click targets, including the transparent cover. The Forever browser job repeats those seven clicks against the rendered panel and checks the displayed result each time. Both tab centers use the recorded one-pixel atlas strips. The initial tab uses the [inferred side order](contracts.md#forever-panel-calibration) only when both sets of stock background textures are visible. The browser uses a measured font file and an inferred scaling rule for the Forever sample. The browser checks fractional text bounds even when the rounded scroll width fits. The [measured tab width](https://github.com/NullStatBonus/wow-checkthat/issues/1031) agrees at 78.33 UI units. The simulated clipped text remains one physical pixel narrower than the game.
- The [Era calibration](contracts.md#era-panel-calibration) matched six of six positions. The stock tab now reads its label width and side dimensions from the matching client. Both tab centers use inferred strips. Chromium measured the tab and clipped label within two physical pixels of the game.
- Compare screenshots at matching UI scale, viewport, build and language in both game clients. Check native font widths, template inheritance, atlas slicing and stacking after reparenting. Treat in-game disagreement as a calibration finding.
- Both captures produced identical resolved media from a matching installation and the corresponding extracted files. Synthetic tests cover the library boundary. Missing art, approximate text and unresolved anchors must stay visible.
- Inspect scene size on larger suites before widening capture. Use a name filter and named steps for long tests. Live updates send full scenes. Incremental transport can follow measured need.
- Keep offline screenshots separate from the in-game evidence store. Never treat a browser result as proof of hardware authorization, auction acceptance or a real transaction.
