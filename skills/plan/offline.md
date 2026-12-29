# Offline blocks and recordings

Read this file only when the scope has logic that can run in the fake client (`offline:` block) or needs recorded game calls (`CTProbe`). For full details see `$CT/docs/offline-and-recordings.md` and `$CT/docs/addon-tests.md`.

## Check Blizzard UI Lua before level 9 tests

Use the CheckThat tools Python for pin preparation. If you have existing pinned trees, set `CT_UI_SOURCE_ERA` and `CT_UI_SOURCE_FOREVER` to their paths. With no path set, preparation downloads the pin once to a folder of the user, which stays when an installed skill updates (`ct setup --ui-source` does both clients). See `$CT/docs/verification.md` for setup.

For each target run `"$PY" "$CT/tools/ui_source.py" --prepare era --helper Accumulate` or use `--prepare forever`. Replace the example helper with the exact census name each test depends on. Repeat `--helper` as needed. Run from the addon folder so the command reads its `.ct.env`. Reuse the configured local checkout for each client. A missing or incorrect configured checkout blocks preparation. Correct the path or clear that variable to use the user's download. Git downloads missing pinned UI files once. The probe checks the client build and loads providers through the harness.

Pass the printed `CT_UI_SOURCE_ERA` or `CT_UI_SOURCE_FOREVER` path explicitly to both `ct test` and `ct offline` in the same environment. Set both for a combined run. Quote paths and never evaluate command output. See `$CT/docs/offline-and-recordings.md` for setup and recovery.

For a level 9 plan with both TOCs, run `ct offline PLAN --addons ROOT --ui-source --client both` for the source comparison. With only `offline.toc`, omit `--client`. Require a passing JUnit suite and check `uiSourcePin` and `uiSourceProviders` for each client. A missing pin, wrong TOC, provider fallback or reported source error blocks the comparison.

For evidence-sensitive runs, add `--require-current-measurements` to `ct test`. Review `measuredCalls` per client. Zero attributed answers provide no measured behavior evidence. Keep required scenario and confidence checks in place.

For the source comparison, use `ct test --ui-source --client era --format json` from the addon folder. Use `--client forever` for Forever or omit the client to check all supported TOCs. The flag verifies each selected checkout and requires providers on every test load. Keep legacy tests in the packaged run or select a separate level 9 test directory with `--tests`. Record the `uiSourcePin` in each client’s confidence result. Check `uiSourceProviders` per client in the JSON and the `ct offline` JUnit properties. Zero means a configured load installed no providers. An absent count gives no source coverage evidence. Investigate `uiSourceErrors` before relying on a result. A positive count alone cannot verify the pin or the behavior of a particular helper.

When both local pins are available, use `ct verify-addon --ui-source` for a second two-client verification. Require `uiSourcePin`, positive provider counts on each client and `seeds.source` equal to `enabled`. The default verification ignores local source paths. Flow replay uses the plain harness in both modes.

For each required helper, add `--ui-helper Accumulate` (replace the name) to `ct test` or `ct offline`. This implies `--ui-source` and checks every load, including reloads. Select clients separately when their helpers differ. Report a missing provider by client and load. Mark installed helpers untested until an assertion exercises their behavior.

For a test that requires Blizzard Lua, use a separate source-dependent hook or test directory (`ct test --tests DIR`). Assert `ctx.uiSourceInstalled("Accumulate")` with the exact helper name, then assert its effect through the addon. Check again after reload. Keep these assertions out of packaged-only runs and hermetic verification.

If setup fails, report the affected client and reason. For packaged checks set its variable to an empty string so settings cannot silently select another tree. Label those results packaged only. Report each required helper's provider, fallback or unknown status and any runtime UI source failures. Count behavior as exercised only with a test that asserts it. A provider count cannot prove live behavior.

## What the fake client can prove

A plan's `offline:` block calls the addon's `CheckThat.Entry` functions in the fake client (`$PY $CT/tools/ct.py offline <plan> --addons <folder above the addon>`) and is cheaper than a player step. Draft offline steps first, then ask for player steps only for what a fake game cannot prove.

- **Level 11 for new blocks.** Set `level: 11` on a new `offline:` block, and mock only functions the TOC's client has.
  - Level 11: level 10 with a server that replies later. After a purchase, a turn-in or another request the addon must wait for the event. A test of such a request gets PARTIAL at most, because the replies follow rules, not a reading of the game.
  - Level 10: level 9 with Blizzard's own UI code on every load. Level 11 needs it too. If the run says that the code is not set up, ask the author before you run `ct setup --ui-source` (about 50 MB for each client). If they do not want it, set `level: 9` and say so in the report.
  - Level 9: documented game functions that nothing models return a typed default (marked `(typed default)` in the answered-nothing list; mock or record when a step depends on the answer).
  - Level 8: TOC dependencies load first from sibling folders, XML frames are created, and the client supplies default answers (character, place, CVars, Settings, addon messages); mock only what a step checks.
  - Level 7: frames answer as in game (`GetName`, `GetAttribute`, `IsEventRegistered`, `OnUpdate` on the clock), and `ctx.combat` fires `PLAYER_REGEN_DISABLED` and `PLAYER_REGEN_ENABLED`.
  - Level 6+: replacing a game global or mocking a game function marks it insecure to `issecurevariable`, matching the real client.
  - Level 5+: any client function can be mocked (except Lua built-ins and the fake client's taint, frame, combat, and timer functions).
- **Both clients.** When the addon ships a TOC per client, add `tocs: { era: ..., forever: ... }` and run `$CT/tools/ct offline plans/<addon>.yaml --client both` so a client-missing API fails in that client's cases.
- **Built-in step kinds:**
  - `call` / `returns` — call a `CheckThat.Entry` function and check return values.
  - `event` — fire a game event with every argument the event always carries.
  - `tooltip` (level 5+) — check lines an addon added to `GameTooltip` (`lines` count, or `equals` / `contains` for any line or one `line`).
  - `groups` — isolate cases that need opposite mocks or a clean start.
  - `reload` — verify state survives `/reload`.
  - `wait` — advance the fake clock for timers.

## Lua hooks and `ct test`

When data steps are not enough, add a `hook` step (level 5+) calling Lua in `offline.hooks` (a file in the addon's repository). Use it to set state, call non-entry code, or assert via `ctx.ns`, `ctx.fire`, `ctx.combat`, `ctx.advance`, `ctx.eq`, and `ctx.same`. Keep each hook function small.

For standalone unit tests of the addon's Lua outside a plan, point the author to `$CT/tools/ct test` and `$CT/docs/addon-tests.md` (same `ctx` API).

## Recording missing game calls with CTProbe

Prefer a recorded answer to a guessed mock: `{ recording: "GetItemInfo(6948)" }` replays the real client return values (labels live in `$CT/tools/recordings/<client>.json`).

When no recording exists for a call:
1. Give the author the full path of `$CT/tools/ctprobe/CTProbe` to copy into `Interface/AddOns/`.
2. In game: run `/ctp record <call>`, then `/reload` and log out.
3. Merge into the addon's repo:
   `$CT/tools/ct recordings --src <CTProbe.lua> -o <addon>/recordings --merge`
4. Add `recordings: <addon>/recordings` to the plan's `offline:` block.

## Required plan check

Read the foundation walkthrough and review file format in `$CT/docs/verification.md`. Write a sibling `NAME.review.json` for each plan. Record prerequisites, side effects and cleanup in the blueprint. Map each applicable card to a real named scenario check or an exact player-only judgment. A player verdict can keep diagnostic assertions without a scenario. Supply the exact observation in `live`. A `liveOnly` card receives no offline credit. Every required assertion still needs a scenario. Never convert missing tests to a player task.

Exercise the addon in one stateful scenario per workflow. Start with `ctx.run("start")`. Use real callbacks, `ctx.slash`, `ctx.entry` and `ctx.reload` as needed. Observe effects independently of the assertion under test. Require a fault that breaks each critical workflow. Add missing tests and manifests when authorized. Otherwise report the gap. Keep intricate actions in optional feature plans.

Run `ct check-plan ADDON PLAN [PLAN ...] --out build/review.json`. Include `--ui-source` when relying on local UI code. For one plan pass its trusted `--hooks FILE`. Investigate every partial source match. Report replay, test results by card and client, live observations and route costs before and after grouping. Check early background completion, skips and each selectable route with `--category ID` or `--retry ID`. Resolve unnecessary returns in the YAML, document necessary ones in the review and recompile. Check the whole set again. Only hand over the exact matching digest after success.

## Optional verification and player handoff

For declared per-client coverage, run `ct test ADDON --require-scenarios FILE`. Add `--confidence` to inspect grades and their evidence, or `--confidence-min HIGH` if the project requires that threshold. Read the level of each type of claim. When a change affects a type that is not HIGH or says `not checked`, give it a check: layout and drawing in the browser preview and then in the game, event order and server answers in the game. Never skip a visual check because the overall level is HIGH. See `$CT/docs/support-rubric.md` for what inferred answers and injected events can establish.

With tests under `ADDON/tests/`, run `ct verify-addon ADDON PLAN --expect-version VERSION --offline-only --faults FILE` to check that named assertions detect author-selected mutations. Supply `--faults` when the author has declared a fault file.

Use `ct verify-addon ADDON PLAN --expect-version VERSION --handoff DIR` to generate the original plan import and a replayed guide for remaining client checks. If eligible scenario defaults still block offline verification, `--diagnostic-handoff DIR` can produce a guide for diagnosis. It leaves the failed gate in place. Send the matching guide and import together. See `$CT/docs/verification.md` for both paths.
