# RowCheck

Check whether a saved selection stays visible after a reload. The example opens a native scroll frame during a RowCheck run and hides it when the run ends. It stores only the selected index. A text label identifies the selected row without relying on color.

[Set up a working folder](../../docs/visual-setup.md#preview-a-test-without-installing-playwright) with `ct` on PATH and a copy of `examples/RowCheck`. Run these examples from that folder. Start with either path.

- [Verify offline](#verify-offline) to test selection, persistence and scroll position with LuaJIT.
- [Verify rendered selection](#verify-rendered-selection) to add browser checks for clicks, text and clipping.

## Verify offline

```sh
ct test examples/RowCheck --require-scenarios examples/RowCheck/tests/scenarios.json --strict --confidence-min HIGH
ct verify-addon examples/RowCheck examples/RowCheck/plans/row.yaml --expect-version 0.1.0 --offline-only --handoff build/rows --out build/rows.json
ct validate examples/RowCheck/plans/row.yaml
ct replay-flow examples/RowCheck/plans/row.yaml
ct compile examples/RowCheck/plans/row.yaml -o build/row.ct
```

Read `build/rows/guide.txt` and use `build/rows/plan.ct` for the guided run. To require both prepared Blizzard UI checkouts, repeat verification with `--ui-source` and a new handoff directory.

The offline test checks the selected label against both edges and the top and bottom of the scroll area. Because RowCheck is CheckThat's built-in verification pilot, `ct verify-addon` automatically runs 11 hardcoded pilot faults (`ROW_FAULTS`) per client against `RowCheck/Core.lua` without needing `--faults` (for your own addon, supply your own `tests/faults.json` via `--faults`; see [Author-selected faults](../../docs/verification.md#check-that-a-test-catches-a-known-defect)). Font width is modeled; the in-game check confirms that the text actually fits.

Both clients must verify the named scenario. Replay supplies synthetic facts. Its warning about waiting for a press is intentional. After reload, the offline test checks that the selected row is visible and fits vertically inside the list. For this fixed layout, subtract the scroll offset from the distance below the content’s top edge, then add the row height to find the bottom. Only the player can confirm that the game renders every letter without clipping.

## Verify rendered selection

[Install Node.js 22, Playwright and Chromium](../../docs/visual-setup.md#set-up-automated-browser-checks). Use the [working folder](../../docs/visual-setup.md#preview-a-test-without-installing-playwright) containing `examples/RowCheck`. This version 2 plan runs independently of the offline walkthrough. The synthetic profile needs no WoW files.

```sh
ct check-plan examples/RowCheck examples/RowCheck/plans/rendered.yaml --visual --visual-profile synthetic --build-dir build/rows-rendered --out build/rows-rendered.json
```

Expect four passing rendered cards in `build/rows-rendered.json`, two per client. A browser click at the selection button’s center runs its Lua callback once. After a simulated reload, the browser checks the label’s text, fit and paint. Lua checks the saved selection and scroll offset. Only WoW can confirm how the native label looks.

## Check in game

Install `examples/RowCheck` beside CheckThat and enable both. *(Note: this demo addon declares `## Dependencies: CheckThat` in its TOC so it opens only during a CheckThat run; in a production addon, keep CheckThat optional and guard every `CheckThat.*` call—see [Make your addon testable](../../docs/debug-logging.md).)* On each client, type `/ct import` and paste the contents of the file produced by your chosen path.

| Path | File to import |
| --- | --- |
| Rendered selection with CheckThat 1.6.0 or newer | `build/rows-rendered/rendered.ct` |
| Offline verification | `build/rows/plan.ct` or the separately compiled `build/row.ct` |

Start the plan with `/ct start RowCheck`. Keep the list unobstructed. Both plans measure position automatically. The rendered plan leaves the older **Check position** button visible. You can ignore it. The offline plan hides it.

There are four checks. One runs in the background. Click **Select row 12** once, even if the row is already selected. Use **Run** on the next card to reload. A background check reads the saved selection during loading. The final card measures the position automatically. Leave the list untouched. Press Pass if the full selected label is visible. Press Partial for clipping, Fail for a missing row, or Skip if you cannot see the list. Use Undo to repeat a decision. If you return after another reload, use `/ct status run` to confirm RowCheck is active. Open `/ct tracker` to find the unfinished card. When all four checks have a result, type `/reload` to save them. Use `/ct end` only if you want to close the run.

## Compare evidence

Use the source plan that matches your import. These commands use the offline plan. If you imported `rendered.ct`, replace `plans/row.yaml` with `plans/rendered.yaml` in every command below, including replay.

```sh
ct collect --plan examples/RowCheck/plans/row.yaml --dest evidence
ct drift examples/RowCheck/plans/row.yaml --tests examples/RowCheck --dest evidence --expect-version 0.1.0 --require-evidence
```

Missing, stale or incomplete comparisons keep this gate open. A correct position with clipped text needs a rendering investigation. Keep raw evidence private. Reproduce an observed state error in the offline test using only the relevant numeric values.

## Replay one failed offset

If the position assertion failed, replace `<run-id>` with the exact ID of the finished run.

```sh
ct replay examples/RowCheck/plans/row.yaml --run <run-id> --dest evidence --expect-version 0.1.0 --fact row.restore offset --save-fixture build/row-offset
ct replay examples/RowCheck/plans/row.yaml --sv build/row-offset --fact row.restore offset
```

An offset of 190 must fail both commands with exit 1. The accepted range is 191 to 192. A visual failure with a valid offset produces no numeric fixture. Keep the visual verdict for in-game review.
