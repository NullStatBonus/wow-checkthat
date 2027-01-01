# CheckThat examples

Four small addons showing CheckThat from your first offline Lua unit test through browser visual gates and in-game verification. Copy an example into a writable folder before running commands so your toolkit stays clean.

All examples target both **Classic Era** and **WoW Forever**. At default offline level 11, run `ct setup --ui-source` once per game version ([Set up the tools](../docs/setup.md)), or pass `CT_TEST_LEVEL=9` for `ct test` without Blizzard's UI code.

| Step | Example | What it teaches |
| --- | --- | --- |
| **1** | [`HelloCT`](HelloCT/README.md) | Minimal 30-line addon: `ct test`, `scenarios.json`, `faults.json`, `ct check`, `ct verify-addon`, and a format 1 plan (`plans/hello.yaml`). |
| **2** | [`LootCheck`](LootCheck/README.md) | Native scroll frame + bundled TGA artwork: `--render` timeline, deliberate scroll regression replay, format 2 `ct check-plan --visual`, and in-game handoff. |
| **3** | [`RowCheck`](RowCheck/README.md) | Scroll selection & persistence across reload: strict two-client `ct verify-addon`, format 2 rendered click + label clipping checks, and `ct replay --fact` numeric discrepancy replay. |
| **4** | [`PaintCheck`](PaintCheck/README.md) | Visual rendering calibration: `SetGradient`, `SetBackdrop`, image colors, plain `EditBox` without template chrome, and Era vs Forever font-shadow differences. |

Start with [`HelloCT/README.md`](HelloCT/README.md) or follow the guided [Quick Start](../docs/getting-started.md).
