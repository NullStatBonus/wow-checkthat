---
name: ct-write-tests
description: Write or fix offline Lua tests for a World of Warcraft addon (Classic Era, WoW Forever) with "ct test", which runs the addon in a fake client without the game. Use when the user asks for addon unit tests, offline tests, "ct test" files, a failing ct test, or a regression test for an addon bug. For in-game test plans use ct-test-plan; to review finished in-game runs use ct-verify.
---

# Write offline addon tests

Test what a player can see or lose. Use the player's own paths. Read [reference.md](reference.md) before you write your first test.

## 0. Find the tools

Use `ct` on the PATH. Else use `../ct-test-plan/ct/tools/ct.py` beside this folder, or `tools/ct.py` in a CheckThat checkout. Use its Python environment if one exists (`ct setup` creates it). `ct test` needs `luajit`. It runs level 11, which also needs Blizzard's UI code. If the run says that the code is not set up, ask the author before you run `ct setup --ui-source` (about 50 MB for each client). Without it, use `level = 9` in the test and say so in the report. The reply to a request, such as a purchase, comes later at level 11, so an addon that does not wait fails. That is a fault of the addon, so do not lower the level for it. Run `ct doctor --tools` if a command does not start. If none works, stop and tell the user. Do not invent results.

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
- Never guess a WoW API or event payload. Read `docs/addon-tests.md`, the addon's code, or the API documentation. When you cannot confirm it, say so.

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
