---
name: ct-write-tests
description: Write or fix offline Lua tests for a World of Warcraft addon (Classic Era, WoW Forever) with "ct test", which runs the addon in a fake client without the game. Use when the user asks for addon unit tests, offline tests, "ct test" files, a failing ct test, or a regression test for an addon bug. For in-game test plans use ct-test-plan; to review finished in-game runs use ct-verify.
---

# Write offline addon tests

Test what a player can see or lose. Use the player's own paths. Read [reference.md](reference.md) before you write your first test.

## 0. Find the tools

Use `ct` on the `PATH`. Otherwise use `../ct-test-plan/ct/tools/ct.py` beside this folder (with `../ct-test-plan/.venv/bin/python`, or the per-user Python created by `ct setup` at `$XDG_DATA_HOME/checkthat/venv/bin/python` — default `~/.local/share/checkthat/venv/bin/python`, Windows `%LOCALAPPDATA%\checkthat\venv\Scripts\python.exe`), or `tools/ct.py` in a CheckThat checkout.

- Read `$CT/VERSION` (when running from an installed bundle) or run `ct doctor --tools` to check the toolkit version, Python packages, LuaJIT, and Blizzard UI source status.
- If a trusted CheckThat checkout is available, verify installed copies before running them: `ct doctor --tools --compare-skills <skills-parent>` and `python3 <checkout>/tools/verify_toolkit.py --installed "$CT"`.
- `ct test` needs `luajit` and runs offline **level 11** by default, which needs Blizzard's UI code (`ct setup --ui-source`, ~50 MB per client; ask the author before downloading). Without Blizzard's UI code, use `level = 9` in tests and say so in the report. At level 11 server replies arrive asynchronously—if an addon reads money or bags before the reply arrives, that is an addon bug, so do not lower the level to hide it. If tools cannot start, stop and tell the user. Do not invent results.

## 1. Find the behaviors

Read the TOC files and the Lua they load. List each behavior as one sentence: "after X, the player sees Y". Include:

- slash commands and every option they take;
- events the addon reacts to;
- buttons, check boxes, edit boxes;
- saved settings after a reload;
- what happens in combat.

Skip private helpers that no player path reaches. Ask the user which behaviors matter only when the list is long.

## 2. Start the test file

From the folder that holds the addon folder:

```sh
ct init MyAddon     # writes a first smoke test and runs it
```

If your `ct` has no `init` command, write `MyAddon/tests/test_smoke.lua` yourself: one `ct.test` that loads the addon and calls `ctx.assertClean()`. Keep existing tests.

## 3. Write one test for each behavior

- Drive it through `ctx`: `fire`, `slash`, `click`, `type`, `combat`, `reload`, `advance`.
- Do not call the addon's handler functions directly.
- Check what the player sees or what is saved. Do not only check that no error came.
- Name the test after the behavior.
- Never guess a WoW API or event payload. Read `docs/addon-tests.md`, `docs/fixtures.md`, `docs/offline-levels.md`, the addon's code, or the API documentation. When you cannot confirm it, say so.

## 4. Run on both clients

```sh
ct test MyAddon --confidence
```

The default runs Era and Forever when the addon has a TOC for each. Fix a failed test by reading the message first. If the addon is wrong, report the bug. Do not weaken the check to make it pass.

## 5. Prove each test can fail

Break the behavior in a scratch copy of the addon and run the tests on the copy. The test for that behavior must fail. A test that still passes is wrong: fix it. See "Prove that a test can fail" in [reference.md](reference.md).

## 6. Report

- the behaviors covered, and the ones not covered and why;
- the command you ran and its result for each client;
- the confidence level, the assumptions it names, and every type of claim that is not HIGH or says `not checked`;
- the breakage you used to prove each test;
- what still needs the game.

An offline pass shows that the code did this in the fake client. It does not prove the game does. Hand visual and live-only behaviors to the `ct-test-plan` skill.
