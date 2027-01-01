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

Install Python 3, LuaJIT, Git (for level 11 Blizzard UI source), and a pinned CheckThat toolkit release on the CI runner, then run `ct check`:

```yaml
# .github/workflows/checkthat.yml (Ubuntu runner)
- name: Install LuaJIT and CheckThat toolkit
  run: |
    sudo apt-get update && sudo apt-get install -y luajit python3 python3-venv unzip
    curl -fsSL -o /tmp/checkthat.zip \
      https://github.com/NullStatBonus/wow-checkthat/releases/download/v1.9.0/CheckThat-toolkit-1.9.0.zip
    unzip -q /tmp/checkthat.zip -d "$RUNNER_TEMP/ct"
    CT="$RUNNER_TEMP/ct/ct-test-plan/ct"
    chmod +x "$CT/tools/ct"
    python3 "$CT/tools/ct.py" setup
    "$CT/tools/ct" setup --ui-source   # omit if tests declare level = 9
    echo "$CT/tools" >> "$GITHUB_PATH"
```

Run one command once `ct` is on `PATH`:

```sh
ct check MyAddon plans/myaddon.yaml --strict --report build/report.md
```

It runs your tests on each client that the addon has a TOC for, checks the plan, its log lines and its `offline:` block, and replays the import. It exits with an error at the first failure. `--strict` also fails on a log line that the source lacks, a missing required scenario and a skipped stage. A stage that does not apply to your addon shows `n/a` and passes. Publish `build/report.md` with the build.

- **No plan yet:** leave the plan out: `ct check MyAddon --strict`. Add `--tests tests` when the tests are outside the addon folder.
- **With a plan:** declare `purpose: foundation` or `purpose: feature` in the plan YAML, keep the tests in `MyAddon/tests/` with `scenarios.json` and `faults.json` (required by `ct check-plan` for foundation and critical feature scenarios), and put the `NAME.review.json` file beside the plan. See [Check a plan before handoff](verification.md#check-a-plan-before-handoff).
- **Blizzard UI code in CI:** default level 11 runs need Git and `ct setup --ui-source` in the job before `ct check` or `ct test` (never upload or cache that code in CI; [Run Blizzard's own UI Lua](offline-and-recordings.md#run-blizzards-own-ui-lua-optional)). If the job cannot download it, set `level = 9` in tests and offline blocks (`CT_TEST_LEVEL=9` sets level 9 for `ct test` and `ct check-plan`, but `ct verify-addon` ignores it and still runs level 11 unless the tests themselves declare `level = 9`).
- **Timeouts and cache in CI:** each test stops after 300 seconds by default (`CT_TEST_TIMEOUT` changes the limit; [Time and script limits](addon-tests.md#good-to-know)). Set `CT_CACHE=0` to disable the compiled test cache ([Fast test start and cache](addon-tests.md#fast-test-start-and-cache)).

The single commands (`ct test`, `ct validate`, `ct lines`, `ct replay-flow`, `ct offline`) stay for when you work on one part.

For format 2 plans, [set up visual testing](visual-setup.md#set-up-automated-browser-checks) on the CI runner, including `NODE_PATH`, Chromium (`playwright install --with-deps chromium` on Linux), and Pillow if your addon uses BLP or compressed/24-bit TGA textures. Keep the plan review, scenario manifest and applicable faults with your source.

- **Public cloud CI (no private WoW assets):** use `--visual-profile synthetic` (strips `Fonts\FRIZQT__.TTF` only; other WoW fonts still need local assets):
  ```sh
  ct check-plan MyAddon plans/rendered.yaml --visual --visual-profile synthetic --build-dir build/rendered --out build/rendered.json
  ```
- **Local or self-hosted runner with private game art:** `ct check --visual` does not take `--art` or `--wow`, so run `ct check-plan` directly with `--art`:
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

Before a first live run, run the local gate below. For a two-client verification report, use the [verification guide](verification.md) with the required scenarios under `MyAddon/tests/`. Its offline gate checks assertion coverage, confidence, and author faults when you pass `--faults` (`ct verify-addon` does not auto-discover `faults.json` unless you pass it). Use the version from both addon TOCs:

```sh
ct verify-addon MyAddon plans/myaddon.yaml --expect-version <addon-version> --offline-only --faults MyAddon/tests/faults.json --out build/verification.json
```

## 4. Before sending a plan to a tester

Run the same command as CI before asking someone to play the plan in WoW. It also writes the import to `build/myaddon.ct`:

```sh
ct check MyAddon plans/myaddon.yaml --strict
```

For format 2 plans, run the rendered gate with the same browser and assets as CI. Send the compiled import from that successful check. Leave the native observations for the tester. See [Verify rendered plan cards](visual-setup.md#verify-rendered-plan-cards).

## 5. Optional: `AGENTS.md` snippet for coding agents

To have a coding agent build or update the whole integration, point it at [CheckThat integration contract for coding agents](agent-integration.md). For an installed release, use the contract from the matching release tag. When reviewing a change, use the contract and toolkit from the same commit. Follow its Procedure to update the bridge file, tests and plans. Write the integration stamp only after every applicable Verify command passed. Keep an existing stamp if any required check remains open.

If you use coding-agent skills ([Coding-agent skills](skills.md)), paste this section into your addon repository's `AGENTS.md`, replace the placeholder names, and add the `CheckThat integration:` stamp from [agent-integration.md](agent-integration.md) once the Verify commands pass. (With the Claude Code plugin, the skill names are `/checkthat:plan`, `/checkthat:verify`, and `/checkthat:write-tests`; with the toolkit zip, they are `/ct-test-plan`, `/ct-verify`, and `/ct-write-tests`.)

```markdown
## CheckThat

CheckThat runs fast offline Lua tests (`ct test`) and guided in-game test plans. Write offline tests with `/ct-write-tests`, author plans with `/ct-test-plan`, and read finished runs with `/ct-verify`.

- **Unit tests first.** Put logic, event, saved-variable, and mock tests in `MyAddon/tests/test_*.lua` (excluded in `.pkgmeta` `ignore:` when packaging) and run `ct test MyAddon`. (Only use a separate top-level `tests/` folder with `--tests tests` when you do not use plans, `ct check-plan`, or `ct verify-addon`.) Reserve in-game plan steps for what the fake client cannot prove.
- **The plan lives here.** `plans/myaddon.yaml` is the plan of record. Update it in the same change as any log line, fact, or entry it checks. Keep the first step as a version check. Never renumber or rename a step id.
- **Prefer automatic steps.** Any check proven by a log line, a fact, or an entry should be an `auto` step. Keep manual steps for what only eyes on screen can confirm.
- **Stable log lines.** Write one log line at each decision point with the values that prove it. Rewording a checked line is a plan change. Never log character names or chat text.
- **One integration file.** Keep all `CheckThat` calls in one file, each guarded, so the addon works without CheckThat.
- **Declare slash commands.** Call `CheckThat.Commands("MyAddon", { "/my" })` at load (or `PLAYER_LOGIN`) and list the same prefixes in the plan's `commands:` so steps get Run buttons.
- **Pre-run gate:** Run `ct check MyAddon plans/myaddon.yaml --strict`. It tests the addon on each client, checks the plan and writes `build/myaddon.ct`. Fix every finding before testing in WoW. For a format 2 plan, run `ct check-plan MyAddon plans/rendered.yaml --visual --art /path/to/private/art --build-dir build/rendered --out build/rendered.json` with the configured browser and local assets (or `--visual-profile synthetic` in public CI when only `Fonts\FRIZQT__.TTF` is used).
```
