# Offline blocks and recordings

Read this file only when the scope has logic that can run in the fake client (`offline:` block) or needs recorded game calls (`CTProbe`). For full details see `$CT/docs/offline-and-recordings.md`, `$CT/docs/offline-levels.md`, and `$CT/docs/addon-tests.md`.

## Default level 11 and Blizzard UI Lua

New `offline:` blocks and `ct test` files default to **offline level 11** (level 9 + Blizzard's own UI code on every load + delayed shared-server replies + Forever dungeon unit secrecy).

1. Run `ct setup --ui-source` once per game version (downloads ~50 MB per client to the user cache and verifies the pins; ask the author before downloading). Levels 10 and 11 find that cached copy automatically.
2. If the author cannot or does not want to download Blizzard's UI code, set `level: 9` in the `offline:` block (or `level = 9` in `ct test`) and state that in the report.
3. For a test that requires a specific Blizzard helper, use a separate source-dependent hook or test directory (`ct test --tests DIR`), assert `ctx.uiSourceInstalled("Accumulate")` with the exact helper name, and assert its effect through the addon (and after reload). Keep these assertions out of packaged-only runs and hermetic verification.

## Explicit `--ui-source` pin checks (level 9 and `verify-addon`)

When running explicit `--ui-source` verification on level 9 tests, `ct offline`, or `ct verify-addon`, use the CheckThat tools Python for pin preparation. If you have existing pinned trees, set `CT_UI_SOURCE_ERA` and `CT_UI_SOURCE_FOREVER` to their paths. With no path set, preparation downloads the pin once to a folder of the user, which stays when an installed skill updates (`ct setup --ui-source` does both clients). See `$CT/docs/verification.md` for setup.

- For each target run `"$PY" "$CT/tools/ui_source.py" --prepare era --helper Accumulate` or use `--prepare forever` (replace the helper with the exact census name your test needs; repeat `--helper` as needed). Run from the addon folder so it reads `.ct.env`. Reuse the configured local checkout for each client; a missing or incorrect checkout blocks preparation (fix the path or clear the variable to use the user cache).
- Pass the printed `CT_UI_SOURCE_ERA` or `CT_UI_SOURCE_FOREVER` path explicitly in the same environment to `ct test --ui-source` and `ct offline`. Quote paths and never evaluate command output.
- For a level 9 plan with both TOCs, run `ct offline PLAN --addons ROOT --ui-source --client both` (omit `--client` when only `offline.toc` exists). For addon tests, run `ct test --ui-source --client era --format json` (or `--client forever`, or omit `--client` for all supported TOCs). For two-client verification, run `ct verify-addon --ui-source` (require `uiSourcePin`, positive `uiSourceProviders`, and `seeds.source == "enabled"`).
- Add repeatable `--ui-helper Accumulate` to `ct test` or `ct offline` to require exact Blizzard providers across every load and reload (implies `--ui-source`). Add `--require-current-measurements` to `ct test` for evidence-sensitive runs and review `measuredCalls`.
- Record `uiSourcePin`, check `uiSourceProviders` (zero means a load fell back to packaged behavior), and investigate any `uiSourceErrors` before relying on a result. If setup fails, report the affected client and reason; for packaged checks set that client's variable to `""` and label results packaged only.

## What the fake client can prove

A plan's `offline:` block calls the addon's `CheckThat.Entry` functions in the fake client (`$PY $CT/tools/ct.py offline <plan> --addons <folder above the addon>`) and is cheaper than a player step. Draft offline steps first, then ask for player steps only for what a fake game cannot prove.

- **Level 11 for new blocks.** Set `level: 11` on a new `offline:` block, and mock only functions the TOC's client has:
  - **Level 11:** Level 10 with a server that replies later (`ctx.settle()` / `ctx.advance`) and Forever dungeon unit secrecy. Server-rule replies cap confidence at PARTIAL.
  - **Level 10:** Level 9 with Blizzard's own UI code on every load (`ct setup --ui-source`; set `level: 9` if unavailable).
  - **Level 9:** Documented unmodeled functions return typed defaults (`(typed default)`); full `ctx.character` and `ctx.state` models.
  - **Level 8:** TOC dependencies load from sibling folders, XML frames build, and default character/CVar/Settings/addon-message models apply.
  - **Level 7:** Real widget methods, `OnUpdate`, combat events, dialogs, chat, tooltips, and `uncachedItems`.
  - **Level 5–6:** Broad API mocking (outside `Runner.UNMOCKABLE`), `tocs`, `recordings`, `hooks`, and persistent global taint tracking.
- **Both clients.** When the addon ships a TOC per client, add `tocs: { era: ..., forever: ... }` and run `$CT/tools/ct offline plans/<addon>.yaml --client both`.
- **Built-in step kinds:** `call`/`returns`, `event`, `tooltip` (level 5+), `groups`, `reload`, `wait`.

## Lua hooks and `ct test`

When YAML steps are not enough, add a `hook` step calling Lua in `offline.hooks` using `ctx.ns`, `ctx.fire`, `ctx.combat`, `ctx.advance`, `ctx.eq`, and `ctx.same`. For standalone unit tests outside a plan, use `$CT/tools/ct test` and `$CT/docs/addon-tests.md` (same `ctx` API).

## Recording missing game calls with CTProbe

Prefer a recorded answer to a guessed mock: `{ recording: "GetItemInfo(6948)" }` replays real client return values (`$CT/tools/recordings/<client>.json`). When no recording exists:

1. Give the author `$CT/tools/ctprobe/CTProbe` to copy into `Interface/AddOns/`.
2. In game: run `/ctp record <call>`, then `/reload`.
3. Export into the addon's repo: `$CT/tools/ct recordings --src <CTProbe.lua> -o <addon>/recordings --merge`.
4. Add `recordings: <addon>/recordings` to the plan's `offline:` block.

## Required plan check

Read the foundation walkthrough and review file format in `$CT/docs/verification.md`. Write a sibling `NAME.review.json` for each plan mapping every expanded card to a real named scenario check or an exact `live` observation (`liveOnly` cards earn no offline credit; every required assertion still needs a scenario). Exercise the addon in one stateful scenario per workflow (`ctx.run("start")`, real callbacks, `ctx.slash`, `ctx.entry`, `ctx.reload`) with a detecting fault per critical scenario in `faults.json`.

Run `ct check-plan ADDON PLAN [PLAN ...] --out build/review.json` (with `--ui-source` when relying on local UI code, `--hooks FILE` for one plan's hooks, or `--visual` for `ct: 2`). Inspect `partialSources`, check selectable routes with `--category ID` or `--retry ID`, fix unnecessary returns in YAML, recompile, and hand over only the exact matching digest after passing.

## Optional verification and player handoff

Run `ct test ADDON --require-scenarios FILE --confidence` (or `--confidence-min HIGH`). Inspect **What this result covers**: whenever a change affects a claim type below HIGH or `not checked`, check layout/drawing in browser preview and WoW, and event order/server answers in WoW. Never skip a visual check because overall confidence is HIGH. See `$CT/docs/support-rubric.md`.

Use `ct verify-addon ADDON PLAN --expect-version VERSION --offline-only --faults FILE` to verify author faults, `--handoff DIR` for the remaining player guide and import, or `--diagnostic-handoff DIR` when eligible defaults block offline verification (leaves the failed gate in place). See `$CT/docs/verification.md`.
