# RowCheck

Check whether a saved selection stays visible after a reload. The example opens a native scroll frame during a RowCheck run and hides it when the run ends. It stores only the selected index. A text label identifies the selected row without relying on color.

## Verify offline

Run these commands from the toolkit root with LuaJIT installed. If you copied just the example folder, run from its parent and remove the `examples/` prefix. See the [verification walkthrough](../../docs/verification.md) for both examples.

```sh
ct test examples/RowCheck --require-scenarios examples/RowCheck/tests/scenarios.json --strict --confidence-min HIGH
ct verify-addon examples/RowCheck examples/RowCheck/plans/row.yaml --expect-version 0.1.0 --offline-only --handoff build/rows --out build/rows.json
ct validate examples/RowCheck/plans/row.yaml
ct replay-flow examples/RowCheck/plans/row.yaml
ct compile examples/RowCheck/plans/row.yaml -o build/row.ct
```

Read `build/rows/guide.txt` and use `build/rows/plan.ct` for the guided run. To require both prepared Blizzard UI checkouts, repeat verification with `--ui-source` and a new handoff directory.

The offline test checks the selected label against both edges and the top and bottom of the scroll area. The bundled verifier runs 11 faults per client and requires each to fail at its intended assertion. Font width is modeled. The in-game check confirms that the text actually fits.

Both clients must verify the named scenario. Replay supplies synthetic facts. Its warning about waiting for a press is intentional. After reload, the offline test checks that the selected row is visible and fits vertically inside the list. For this fixed layout, subtract the scroll offset from the distance below the content’s top edge, then add the row height to find the bottom. Only the player can confirm that the game renders every letter without clipping.

## Check in game

Install the RowCheck folder beside CheckThat and enable both. On each client use `/ct import` to paste the contents of `build/row.ct`. Start the plan with `/ct start RowCheck`. Keep the list unobstructed.

There are four checks. One runs in the background. Click **Select row 12** once, even if the row is already selected. Use **Run** on the next card to reload. The bundled plan hides the **Check position** button used by older manual plans. A background check reads the saved selection during loading. The final card measures the position automatically. Leave the list untouched. Press Pass if the full selected label is visible. Press Partial for clipping, Fail for a missing row, or Skip if you cannot see the list. Use Undo to repeat a decision. If you return after another reload, use `/ct status run` to confirm RowCheck is active. Open `/ct tracker` to find the unfinished card. When all four checks have a result, type `/reload` to save them. Use `/ct end` only if you want to close the run.

## Compare evidence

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
