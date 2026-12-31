# CheckThat — Make your addon testable

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

A CheckThat plan can verify steps automatically when your addon writes clear debug log lines or calls CheckThat's guarded public API. Without objective evidence, a tester has to judge steps by eye and reports have nothing to prove.

All CheckThat integration is optional. Guard every `CheckThat.*` call so your addon behaves identically for players who do not have CheckThat installed.

## Add `OptionalDeps: CheckThat` to your TOC

Add one line to each of your addon's `.toc` files:

```ini
## OptionalDeps: CheckThat
```

This tells WoW to load CheckThat before your addon whenever both are installed, while keeping CheckThat completely optional. Keep all `CheckThat.*` calls in one file (for example `CheckThatBridge.lua`), and check each method before calling it.

If you prefer not to add `OptionalDeps`, register `CheckThat.Entry`, `CheckThat.Commands`, and `CheckThat.OnRun` inside a `PLAYER_LOGIN` handler so CheckThat is already loaded even if your addon sorts alphabetically before it. Avoid registering inside `ADDON_LOADED("CheckThat")`: CheckThat exports `_G.CheckThat` inside its AceAddon `OnInitialize` callback, so a frame created before Ace3 loads still sees `CheckThat` as `nil` during its own `ADDON_LOADED` handler. Read the active provider at each call. With no provider, omit the optional reporting and registration. An older provider may support some methods and lack others. `API_VERSION` is for diagnostics and tests.

## CheckThat's debug report

Turn recording on with `/ct debug on` and open the report with `/ct log`. Select the text and press Ctrl+C to copy, or Ctrl+A then Ctrl+C to copy everything. The report remains a read-only snapshot while new events arrive. Reopen it to include newer entries. Escape closes it. `/ct log clear` asks for confirmation before clearing the debug history. Runs, test results, captures and facts remain available.

New report lines use a time, addon name, level and area, for example `14:02:10 [CheckThat] [INFO] [ct] status requested`. Older history can still show its original timestamp and message. The saved evidence message and numeric clock remain available for plans and timed checks. The displayed clock is for reading the report. The library section identifies the bundled and active providers. Profiles requires an active LibThatThat provider of minor 16 or later that supplies the Profiles control. Include the library section when reporting a display or compatibility problem. The report also shows `profile = <name>`. Successful profile operations record `profile changed to <name>`, `profile copied from <name>`, `profile reset` or `profile deleted <name>` when recording is on.

## Debug log pattern

If your addon already has a debug log, CheckThat can read it directly. If you are adding one, this pattern works cleanly with plans and reviewers:

- **Off by default.** Start recording only when the player turns it on. Still record hard failures that disable a feature so debug reports always explain missing behavior.
- **Slash commands.** Provide `/my debug on`, `/my debug off`, `/my log` (opens a copyable report window), and `/my log clear` (clears the log after confirmation).
- **Settings labels.** Use **"Record debug information"** and **"Show debug report"** on your settings page.
- **Bounded buffer.** Keep only the newest few hundred entries (for example 300) in saved variables, each with a timestamp.
- **One area per line.** Prefix lines with a subsystem tag such as `merchant`, `bags`, `confirm`, or `filter` so checks and reviewers can target one feature cleanly.
- **Clear scope.** Know whether your log lives in account-wide `SavedVariables` or `SavedVariablesPerCharacter`, and name that exact variable in your plan's `logs:` section.

### What makes a good log line

1. **One fact per line, with the values that matter.** Write `items: spent 1200 counted (money dropped 1200, price 1200)` instead of `entered handler`.
2. **Log refusals and skips, not just successes.** Negative cases and `absent` checks rely on lines like `confirm: declined item` or `sell: skipped in combat` to prove the code path ran.
3. **Log at the decision point.** Emit the line where your code makes the decision, not in a startup wrapper.
4. **Use a consistent failure marker.** For example `FAILED: <reason>` or `reset: <action> failed: <reason>`.
5. **Log toggles in both directions.** Write both `filter: enabled` and `filter: disabled` so a plan can verify both states.
6. **Keep wording stable.** Plans match log text directly. Rewording a checked line is a plan change—update your plan in the same commit and run `ct lines`.
7. **Mark session boundaries.** A line such as `---- login ----` makes saved logs easier to read across reloads.
8. **Keep personal data out.** Never log character names, BattleTags, or chat text—logs are copied into collected evidence.

### How a plan matches your log

| Goal | Assertion | Notes |
| --- | --- | --- |
| Exact line | `equals` | Whole line must match. |
| Stable substring | `contains` | Preferred when lines include dynamic numbers or names. |
| Dynamic pattern | `pattern` | Lua pattern (up to 200 characters), such as `^%[my%] sold %d+ items$`. |
| Must not happen | `absent: true` | Pair with a refusal or skip line to prove the code path ran. |
| Lines during this step | `scope: attempt` | Default; survives `/reload`. Use `scope: session` only for lines from earlier steps. |
| Lines since run start | `scope: run` | Survives `/reload`. Ideal for a final no-Lua-error step. |

Use required assertions for lines written unconditionally on every run of that path. Mark optional extra context with `diagnostic: true`.

### Formats CheckThat reads

Declare your log under `logs:` in your plan YAML using one of two formats:

- **`strings`** — A Lua array of strings (for example `"[bags] count=3"`).
- **`entries`** — A Lua array of `{ t = <seconds>, msg = "<text>" }` tables. Only `entries` logs with numeric timestamps support `within` timing checks in `log-sequence`.

Include `cap: <number>` in your plan's `logs:` entry matching your addon's buffer cap so CheckThat can prove absence and exact counts whenever the log has not rolled over.

Use one clock per source. Epoch seconds from `time()` and elapsed seconds from `GetTime()` both work. For example, an elapsed value of zero is valid. Keep the raw number in `t` and the original matchable message in `msg`. Formatted display times such as `HH:MM:SS` are separate from evidence. When no clock reading is available, omit `t`. Missing or nonnumeric timestamps make timed checks unverified. Untimed checks can still use the messages.

`within` compares seconds between successive matched lines in one source. It cannot compare unrelated clocks or establish a duration after a clock reset. Keep the clock consistent across reloads and retained entries. An elapsed clock may restart with the client and a wall clock may be adjusted. If the checked lines run backward, CheckThat leaves the timing assertion unverified. Rollover can also lose the saved position of a step or run, leaving its evidence unverified. Use an explicit session marker for review and avoid timing across a reset or missing history.

## Publish a fact

When a result is a typed value (a number, boolean, or short string) or has no debug log line, publish it directly with `CheckThat.Report`:

```lua
if CheckThat and CheckThat.Report then
    CheckThat.Report("MyAddon", "freeSlots", 3)
end
```

- **Records only during a run.** Outside an active CheckThat run, `CheckThat.Report` does nothing and returns `false`. Inside a run, it records `[MyAddon] freeSlots=3` in `CheckThatDB.global.facts` and returns `true`. It never raises an error.
- **Limits.** `addon` is 1–32 characters (`A-Z`, `a-z`, `0-9`, `_`, `-`); `key` is 1–48 characters (same plus `.`); `value` is a boolean, a finite number, or a string up to 120 characters with no control characters. Each addon can record up to 30 facts per second, and CheckThat keeps the newest 300 facts.
- **Report raw values.** Pass numbers as numbers (`3`, not `"3 slots"`) so plans can use `between`, `approx`, `gt`, and `ge` operators.
- **Counting repeated facts.** If a plan checks `count: { exactly: 2 }` or `absent: true`, include a changing value (such as a counter) or declare `cap: 300` on the `facts` log source so identical lines do not blur step boundaries.
- **Plan wiring.** Add CheckThat's facts log under `logs:` (`global: CheckThatDB`, `path: global.facts`, `format: strings`, `cap: 300`) and assert with `kind: fact` or `kind: log`. See [Facts from the addon under test](authoring-plans.md#facts-from-the-addon-under-test).

CheckThat captures Lua errors (`CheckThatDB.global.errors`) and blocked actions (`CheckThatDB.global.blocked`) automatically during a run—you do not need to report those yourself.

### Publish an optional snapshot (API 5)

Use a bounded snapshot when a plan needs structured values. Check the method rather than requiring a particular provider version.

```lua
if CheckThat and type(CheckThat.Snapshot) == "function" then
    CheckThat.Snapshot("MyAddon", "ui", { rows = 3, nested = { visible = true } })
end
```

A plan assertion can read `kind: snapshot`, `addon: MyAddon`, `key: ui`, `path: rows`, `op: eq`, `value: 3`. Limits: `addon` is 1–32 characters, `key` is 1–42 characters, up to 64 snapshots in memory, up to 64 keys per table, depth 4, and strings are truncated at 100 characters. `CheckThat.Snapshot` works even outside an active run, is kept in memory only (publish fresh data after `/reload`), and never raises. A value comparison without available snapshot data stays unverified. API 5 also supports `step.suite`, which runs 1–20 ordered registered entry functions in combat-aware batches with optional `teardown` steps. See [public API](contracts.md#public-api-of-checkthat).

## Expose entry points

Register a function with `CheckThat.Entry` so an in-game step (`call:`) or an `offline:` block can invoke it by name and check its return value:

```lua
if CheckThat and CheckThat.Entry then
    CheckThat.Entry("MyAddon", "count", function()
        return MyAddonDB and MyAddonDB.bags or 0
    end)
end
```

- `CheckThat.Entry(addon, name, fn)` returns `true` when stored and `false` on an invalid name or non-function. It never raises.
- `addon` is 1–32 characters (`A-Z`, `a-z`, `0-9`, `_`, `-`). `name` is 1–42 characters (the same characters plus `.`, as in `selftest.add`).
- In WoW, a step with `call: { addon: MyAddon, entry: count, args: [...] }` (up to 8 literal arguments, `auto: true` or player-judged) calls the function once when the step opens (retrying automatically after combat ends if opened in combat) and records the result as the fact `[MyAddon] entry.count=<result>` (`(none)` for nil, comma-joined for multiple returns, truncated at 100 characters, or `threw: <message>` on error).
- In `ct offline` and `ct test`, `call:` steps and `ctx.entry("count")` invoke the same registered function directly.

## Declare slash commands

Declare your addon's slash prefixes with `CheckThat.Commands` so CheckThat offers **Run** buttons and `CT` macro support for your plan's commands reliably:

```lua
if CheckThat and CheckThat.Commands then
    CheckThat.Commands("MyAddon", { "/my", "/myaddon" })
end
```

- Pass 1 to 8 prefixes, each one word starting with `/` (addon name 1–64 characters). A later call replaces the earlier list.
- Any denied command (`/run`, `/script`, `/dump`, `/console`, debug tools, or CheckThat's reserved prefixes such as `/ct`) causes the whole call to return `false`. It never raises.
- List the same prefixes under `commands:` in your plan YAML so `ct validate` accepts them.

## React to run start and end

Use `CheckThat.OnRun` to switch your addon into test settings when a run starts and restore the player's normal settings when the run ends:

```lua
if CheckThat and CheckThat.OnRun then
    CheckThat.OnRun("MyAddon", function(event, info)
        if event == "start" then
            MyAddon:EnableTestSettings(info.plan)
        else
            MyAddon:RestorePlayerSettings()
        end
    end)
end
```

- `CheckThat.OnRun(addon, fn)` stores one callback per addon (a later call replaces the earlier one) and returns `true` when stored. It runs inside `pcall` only for the current character's open run when the plan names your addon.
- `event` is `"start"` or `"end"`. `info` is a table with `plan` (plan title), `digest`, `runId`, and for `"end"`, `reason` (`"ended"`, `"replaced"`, or `"deleted"`).
- **Survives `/reload`.** A reload or logout never sends `"end"`; CheckThat sends `"start"` again after reload when your callback registers, so make your `"start"` handler safe to run twice.
- **Check at login.** `CheckThat.ActiveRun("MyAddon")` returns the active plan title for the current character (or `nil`). Call it at login to clean up leftover test settings if a run ended while your addon was disabled.
- **Give back exactly what the player had.** Put the player's settings aside once per run, with the run's `runId`, and give that copy back on every `"end"` and at login when no run is open or CheckThat is missing. Leave test settings alone that the player turned on by hand. Prove it with `ct test`, comparing the whole settings table: no plan step can see the end of its own run. The full rule is in the [integration contract](agent-integration.md#rules).
- **Facts at end.** CheckThat closes the run before firing `"end"`, so `CheckThat.Report` called inside an `"end"` handler is ignored.

## Checklist for an addon author

- [ ] `## OptionalDeps: CheckThat` is in each `.toc` file, and every `CheckThat.*` call is guarded.
- [ ] Debug recording is off by default, with `debug on|off` and `log` commands.
- [ ] The debug log is bounded, and each line has an area tag and timestamp.
- [ ] Each behavior a plan checks writes one line at its decision point or calls `CheckThat.Report`.
- [ ] Refusals, skips, and failures write lines too.
- [ ] Log lines and facts include the values that prove the outcome and never contain personal data.
- [ ] Slash prefixes are declared with `CheckThat.Commands` and listed in the plan's `commands:`.
- [ ] Log wording stays stable, or plans are updated in the same change and verified with `ct lines`.
