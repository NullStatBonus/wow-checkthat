# CheckThat — Add tests to an existing addon

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

Start with [Set up the tools](setup.md) and [Run your first addon test](getting-started.md). For an addon with visible controls, [preview a test and check the rendered result](visual-setup.md) before adding the browser step to CI.

This guide shows how to organize an addon repository, wire up CI, and optionally configure coding-agent instructions.

## 1. Choose a repository layout

Keep your addon's shipped folder clean and keep generated files out of Git:

```text
my-addon-repo/
  MyAddon/
    MyAddon_Vanilla.toc
    MyAddon_Camelot.toc
    Core.lua
    CheckThatBridge.lua     # optional: all guarded CheckThat.* calls in one file
  tests/                    # or MyAddon/tests/ if you keep tests inside the addon folder
    test_core.lua
  plans/
    myaddon.yaml            # in-game test plan (optional)
  build/                    # git-ignored: compiled !CT1! plan strings
  evidence/                 # git-ignored: collected in-game runs and reports
```

- **Tests inside the addon folder (`MyAddon/tests/`):** run `ct test MyAddon`. Use this layout for `ct verify-addon` and `ct check-plan`, which read tests only from the addon's own `tests/` directory. Exclude that directory from your addon package if you distribute the addon.
- **Tests outside the addon folder (`tests/`):** pass `--tests` so players do not download test files when you package `MyAddon/`:
  ```sh
  ct test MyAddon --tests tests
  ```
- Add `build/`, `evidence/`, and `.ct.env` to `.gitignore`.
- Never point your addon's scripts or CI at a local CheckThat checkout; install the toolkit or plugin on the machine instead ([Set up the tools](setup.md)).

## 2. Keep CheckThat calls in one optional file

If you use an in-game plan, put all `CheckThat` integration calls in one file and guard every call so your addon works without CheckThat installed:

```lua
if CheckThat and CheckThat.Commands then
    CheckThat.Commands("MyAddon", { "/my", "/myaddon" })
end
```

See [Make your addon testable](debug-logging.md) for debug log conventions, `CheckThat.Report`, `CheckThat.Entry`, `CheckThat.Commands`, and `CheckThat.OnRun`.

## 3. Add CheckThat to CI

Split CI into two jobs: fast offline checks on every pull request, and strict report checks whenever you collect live in-game runs.

### On every pull request (no WoW needed)

Run your Lua unit tests and check your plan files in any CI runner that has Python 3, PyYAML, jsonschema, and LuaJIT:

```sh
ct test MyAddon --tests tests
ct validate plans/myaddon.yaml --addon-src MyAddon
ct lines plans/myaddon.yaml --addon-src MyAddon --strict
ct replay-flow plans/myaddon.yaml
ct offline plans/myaddon.yaml --addons . --client both -o offline.xml
```

Two important rules for CI:

- **`ct offline` only applies to plans with an `offline:` block.** If a plan has no `offline:` block, `ct offline` exits `2`. Run it only on plans that define one.
- **`ct lines` exits `0` by default even when lines are missing.** Add `--strict` in CI so missing log lines or fact keys fail the build.

Publish `offline.xml` with your CI platform's JUnit report step.

For format 2 plans, [set up visual testing](visual-setup.md#run-your-first-rendered-plan) on the CI runner, including `NODE_PATH` and Chromium. Keep the plan review, scenario manifest and applicable faults with your source. Use local assets and run the rendered gate:

```sh
ct check-plan MyAddon plans/rendered.yaml --visual --art /path/to/private/art --build-dir build/rendered --out build/rendered.json
```

Publish `build/rendered.junit.xml` with the other test results.

### On collected in-game runs (release or verification check)

After a tester runs your plan in WoW and you collect the saved variables (`ct collect --plan plans/myaddon.yaml --dest evidence`), generate a strict JUnit report:

```sh
ct report --dest evidence --plan plans/myaddon.yaml --addon-src MyAddon --format junit --out live.xml --strict
```

`--strict` exits `1` if any step failed or is unverified, if there are no runs in `evidence/`, or if a run revision is unreadable. Publish `live.xml` as a JUnit report.

Before a first live run, run the local gate below. For a two-client verification report, use the [verification guide](verification.md) with the required scenarios under `MyAddon/tests/`. Its offline gate checks assertion coverage, confidence and optional faults before you request player evidence. Use the version from both addon TOCs:

```sh
ct verify-addon MyAddon plans/myaddon.yaml --expect-version <addon-version> --offline-only --out build/verification.json
```

## 4. Before sending a plan to a tester

Run these checks locally before asking someone to play the plan in WoW. Resolve failures first. Use `ct test MyAddon` if your tests live inside the addon. Use `--client both` only if the offline block defines both client TOCs.

```sh
ct test MyAddon --tests tests
ct validate plans/myaddon.yaml --addon-src MyAddon
ct lines plans/myaddon.yaml --addon-src MyAddon --strict
ct offline plans/myaddon.yaml --addons . --client both   # when the plan has an offline block
ct replay-flow plans/myaddon.yaml
ct compile plans/myaddon.yaml -o build/myaddon.ct
```

For format 2 plans, run the rendered gate with the same browser and assets as CI. Send the compiled import from that successful check. Leave the native observations for the tester. See [Verify rendered plan cards](addon-tests.md#verify-rendered-plan-cards).

## 5. Optional: `AGENTS.md` snippet for coding agents

To have a coding agent build or update the whole integration, point it at [CheckThat integration contract for coding agents](agent-integration.md). For an installed release, use the contract from the matching release tag. When reviewing a change, use the contract and toolkit from the same commit. Follow its Procedure to update the bridge file, tests and plans. Write the integration stamp only after every applicable Verify command passed. Keep an existing stamp if any required check remains open.

If you use coding-agent skills ([Plan skills](skills.md)), paste this section into your addon repository's `AGENTS.md` and replace the placeholder names. (With the Claude Code plugin, the skill names are `/checkthat:plan` and `/checkthat:verify`; with the toolkit zip, they are `/ct-test-plan` and `/ct-verify`.)

```markdown
## CheckThat

CheckThat runs fast offline Lua tests (`ct test`) and guided in-game test plans. Write plans with `/ct-test-plan` and read finished runs with `/ct-verify`.

- **Unit tests first.** Put logic, event, saved-variable, and mock tests in `tests/test_*.lua` and run `ct test MyAddon --tests tests`. Reserve in-game plan steps for what the fake client cannot prove.
- **The plan lives here.** `plans/myaddon.yaml` is the plan of record. Update it in the same change as any log line, fact, or entry it checks. Keep the first step as a version check. Never renumber or rename a step id.
- **Prefer automatic steps.** Any check proven by a log line, a fact, or an entry should be an `auto` step. Keep manual steps for what only eyes on screen can confirm.
- **Stable log lines.** Write one log line at each decision point with the values that prove it. Rewording a checked line is a plan change. Never log character names or chat text.
- **One integration file.** Keep all `CheckThat` calls in one file, each guarded, so the addon works without CheckThat.
- **Declare slash commands.** Call `CheckThat.Commands("MyAddon", { "/my" })` at load and list the same prefixes in the plan's `commands:` so steps get Run buttons.
- **Pre-run gate:** Run `ct test MyAddon --tests tests`, `ct validate plans/myaddon.yaml --addon-src MyAddon`, `ct lines plans/myaddon.yaml --addon-src MyAddon --strict`, `ct offline plans/myaddon.yaml --addons . --client both` (when the plan has an `offline:` block), `ct replay-flow plans/myaddon.yaml`, and `ct compile plans/myaddon.yaml -o build/myaddon.ct`. Fix every finding before testing in WoW. For a format 2 plan, keep its tests in `MyAddon/tests/` and run `ct check-plan MyAddon plans/rendered.yaml --visual --art /path/to/private/art --build-dir build/rendered --out build/rendered.json` with the configured browser and local assets.
```
