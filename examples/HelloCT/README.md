# HelloCT

A tiny starter addon for CheckThat. It counts bag updates, saves the count and has a plan and a test. Read `Core.lua` first: it is about 30 lines.

| File | What it is |
|---|---|
| `HelloCT_Vanilla.toc`, `HelloCT_Camelot.toc` | The addon's TOC files, for Classic Era and WoW Forever. |
| `Core.lua` | The addon. `/hello` writes the count to chat and tells CheckThat when a run is open. `/hello reset` sets the count to 0 first. |
| `tests/scenarios.json` | Required checks on each client. Run `ct test HelloCT --require-scenarios HelloCT/tests/scenarios.json`. |
| `tests/faults.json` | Two deliberate defects to catch in temporary copies. One freezes the count at 1. The other reverses the reset condition. |
| `tests/test_bags.lua` | A `ct test` file. It fires `BAG_UPDATE` and checks the count. |
| `plans/hello.yaml` | A test plan: a version step, one step in the game and an offline check of the same count. |
| `plans/hello.review.json` | Format 1 review manifest mapping cards to `scenarios.json` labels for `ct check` and `ct check-plan`. |

## Try it

You need the CheckThat toolkit and LuaJIT (`ct doctor --tools` checks whether Python and LuaJIT are ready). `HelloCT` tests run at default offline level 11, which needs Blizzard's UI code once per game version: run `ct setup --ui-source` ([Run Blizzard's own UI Lua](../../docs/offline-and-recordings.md#run-blizzards-own-ui-lua-optional)), or set `CT_TEST_LEVEL=9` for `ct test` alone (`ct verify-addon` ignores `CT_TEST_LEVEL` and always uses level 11 unless tests declare `level = 9`). Copy the `HelloCT` folder into a work folder. Run every command from the folder that holds `HelloCT`, not from inside it. `ct` is the toolkit's launcher (`tools/ct`); `tools/ct.py` takes the same arguments.

```sh
ct check HelloCT HelloCT/plans/hello.yaml
# Or run each step individually:
ct test HelloCT
ct verify-addon HelloCT HelloCT/plans/hello.yaml --expect-version 0.1.0 --offline-only --faults HelloCT/tests/faults.json
ct validate HelloCT/plans/hello.yaml --addon-src HelloCT
ct offline HelloCT/plans/hello.yaml --addons . --client both
ct replay-flow HelloCT/plans/hello.yaml
ct compile HelloCT/plans/hello.yaml -o build/hello.ct
```

What a pass looks like:

- `ct test HelloCT` lists four `ok` lines (two tests on each client) and ends with `test: 4 passed, 0 failed`.
- `ct verify-addon` reports both `stuck-count` and `wrong-reset` as `detected` on each client. Offline verification leaves live evidence open.
- `ct validate` prints `ok` and no warning.
- `ct offline` prints `offline: 6 passed, 0 failed`.
- `ct replay-flow` ends each client with `replay ok`.
- `ct compile` writes `build/hello.ct`.

Two notes on the output:

- `Globals read as nil in this run: HelloCTDB` is normal. The saved variable is nil the first time the addon loads. The report is for finding typos in global names.
- `replay-flow` warns "evidence assumed". It plays the plan with made-up evidence, so it proves the flow of the plan and not the addon.

## In the game

Copy `HelloCT` and CheckThat into `Interface/AddOns`, log in, type `/ct import` and paste the contents of `build/hello.ct`. Run the plan. The plan reads the result from the facts that `/hello` reports, so you do not judge anything by eye.

`offline.toc` in the plan is `HelloCT/HelloCT_Vanilla.toc`: a path from the folder you give to `--addons`. That is why the commands run from the folder that holds `HelloCT`.
