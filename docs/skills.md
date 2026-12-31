# CheckThat — Plan skills

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

**Visual testing** · [Setup and Playwright MCP commands](visual-setup.md) · [Open the tabbed guide locally](visual-setup.html) for Claude Code, Codex or agy.

Three coding-agent skills help you. **`ct-test-plan`** drafts in-game test plans. **`ct-verify`** reviews open and finished runs. **`ct-write-tests`** writes offline tests. They are plain `SKILL.md` folders separate from the in-game `/ct` commands.

Ask your agent in plain words: *"write a CheckThat test plan for this branch"*, *"verify my CheckThat run"*, or *"write offline tests for this addon"*.

## `ct-test-plan`

Inspects your repository first, reuses agreed choices, maps a Plan Blueprint, and drafts validated plan YAML. Specialized guides (`schema-cheatsheet.md`, `plan-shapes.md`, `offline.md`, `revise.md`, `reference.md`) load on demand so the core workflow stays focused.

- **Scopes before drafting.** Puts pure Lua logic into `ct test` ([Test your addon's Lua](addon-tests.md)) or an `offline:` block and keeps in-game steps for what a fake game cannot prove. Never does a blind one-for-one conversion of a manual test document.
- **Plan Blueprint gate.** Maps every scope item or pillar to unit/offline/in-game, auto vs manual, evidence, and clients before writing YAML.
- **Foundation vs. feature plans.** Sets `purpose` on the plan:
  - A **foundation plan** is your release gate: one repeatable, zero-spend check per pillar (8 to 12 steps total) for one character in one location. Keep rare events and optional transactions in a separate live plan.
  - A **feature plan** tests one feature deeply (edge cases, negative cases, combat, or specific characters) when that feature changes.
- **Auto by default, simple steps, and player language.** Defaults to `auto: true` whenever unconditional log lines, facts, or state probes settle a step alone; leaves manual steps only for visuals, sound, or unlogged behavior (ending `expect` with `Press Pass.`). Writes one short active sentence per action/result (<=25 words) or uses a 2–6 item list so the card renders checkboxes, keeping slash commands behind **Run** and never mentioning logs in `expect`. Keeps plans to at most 25 steps and sections to at most 10, splitting larger scopes into a plan set by area.
- **Test settings.** Recommends a test-settings mode when a plan depends on specific addon settings ([Test settings](authoring-plans.md#test-settings)).
- **Recorded mocks.** In `offline:` blocks, prefers real recorded API answers over hand-written mocks, and guides you through recording missing calls with CTProbe (`/ctp record <call>`; see [Record your own calls](offline-and-recordings.md#record-your-own-calls)).
- **Foundation first.** Connects cards to real addon tests and negative controls. Uses [`ct check-plan`](verification.md#check-a-plan-before-handoff) to review travel, replay the exact import and list what still needs a player.
- **Rendered cards.** For a version 2 plan, both new and revised, run [`ct check-plan --visual`](verification.md#verify-the-rendered-handoff) on the exact import. Keep the player's verdict separate.
- **Pre-run gate.** Runs `ct validate` (including quality warnings), `ct compile`, `ct replay-flow`, `ct lines`, `ct offline`, and a card-level review before handing over a plan, fixing every finding first.
- **Post-run revisions.** Classifies failing steps into plan faults, addon faults, or unknown; edits only plan faults; keeps step IDs stable (`ct diff` tracks steps by ID); and tells you whether to `/ct rerun failed` or import the updated plan.
- **Multi-character role sets.** Splits checks needing multiple characters into one plan per role named `<name>.<role>.yaml` (for example `myaddon.bank.yaml` and `myaddon.alt.yaml`), with each preamble naming its partner plans.

## `ct-verify`

Reviews open and finished runs by client, game build and plan. Keep foundation results separate from optional live observations. For example, ten passing foundation checks on Era can coexist with six pending background observations and two skipped mail checks. Keep those passes and collect only the missing evidence. A pending check cannot establish that the event never occurred.

- **Collects and checks health.** Runs `ct collect --plan <plan> --dest evidence` (or reads a `/ct export` string via `ct import-results`) and checks `ct status --dest evidence` before interpreting steps.
- **Reports every verdict and warning.** Runs `ct report --dest evidence --addon-src <addon folder> --plan <plan file>` (or `--expect-version <addon version>`) to flag addon-version mismatches, tool-version mismatches, stale plan digests, contradicted passes, unverified steps, earlier failed attempts, and error call stacks.
- **Deep inspection and comparisons.** Uses `ct show`, `ct diff`, `ct trend`, `ct coverage --evidence`, `ct drift`, and `ct report --format json|junit --strict` as needed. You can also inspect `evidence/` interactively with `ct browse` (optional; requires Textual).
- **Read-only.** Never edits your plan, never modifies addon code, and never writes into the skill folder. Keep `evidence/` out of Git.

For an existing addon, follow the [integration contract](agent-integration.md) with the toolkit from the same release tag or review commit. The contract gives the integration stamp procedure. Use [Verify an addon](verification.md) for required offline scenarios, faults and the remaining player checks.

## `ct-write-tests`

Writes and fixes [`ct test`](addon-tests.md) files for your addon.

- It lists the behaviors a player can see, then writes one test for each.
- It starts from `ct init` and drives the addon through events, slash commands and clicks.
- It breaks a copy of the addon to prove that each test can fail.
- It runs Classic Era and Forever and reads the confidence result.
- It hands visual and live-only checks to `ct-test-plan`. An offline pass does not prove the game.

## Measure a skill change

This section is for work on the skills in a CheckThat checkout. The folder `evals/` holds fixed scenarios. `evals/run.py` runs one scenario with an agent command that you give. It never calls a model by itself.

```sh
.venv/bin/python evals/run.py --list
.venv/bin/python evals/run.py ct-write-tests/kill-counter --out result.json -- my-agent "{prompt}"
```

Replace `my-agent` with your command. It can cost money and it runs with your permissions.

- The script copies the addon and the skill into a new empty folder and runs your command there. This is not a sandbox.
- It replaces `{prompt}`, `{prompt_file}` and `{workdir}` in the arguments. It also sets `CT_EVAL_PROMPT_FILE`, `CT_EVAL_WORKDIR` and `CT_EVAL_CT`.
- `--workdir DIR` keeps the files in an empty folder of your choice. `--timeout SECONDS` stops a slow command (default 1800).
- The JSON result has `passed`, `agent` (exit code, time, log file) and `score`.
- Exit 0 means pass, 1 means fail, 2 means the run could not start or score. A run without LuaJIT, or a plan without a replay, is `incomplete` and exits 2.

For `ct-write-tests`, the tests must pass on the addon on both clients. Then they run on broken copies of the addon. The prompt asks the agent to start each test name with the behavior it checks, such as `reset:`. A broken copy counts as caught only when a test of the broken behavior fails on both clients and passed on the good addon. The result gives the reason (`why`) for each fault that was not caught. The scenario also fails if the agent changes the addon.

For `ct-test-plan`, the script scores each new or changed plan file with `evals/ct-test-plan/score.py` and checks the `expect` block of the scenario.

For `ct-verify`, each scenario has one made-up finished run with at most one problem: a pass without evidence, an old addon version, a pass that the log contradicts, a partial result that the tester calls a pass, or a failed step that a later attempt passes. One run is complete and good. The agent writes `verdict.json`. The script checks the approval, the main reason, the step results and any needless request for more play. `wrong_approval` marks the worst error: an approval that the evidence does not support.

One run shows one sample. Run a scenario more than once before you compare two versions of a skill.

Results of 22 December 2026, one run for each scenario and model:

| Suite | Claude Sonnet 5.6 | Claude Haiku 5.5 | Time for each scenario |
| --- | --- | --- | --- |
| `ct-write-tests` | 3 of 3, 9 of 9 seeded faults caught | 3 of 3, 9 of 9 seeded faults caught | 1 to 2 minutes |
| `ct-test-plan` | 4 of 4 | not run | 40 seconds to 2.5 minutes |

These results are from before the runner checked which test caught a fault. Any failed test counted then.

Results of `ct-verify` on 24 December 2026, three runs for each scenario and model:

| | Claude Sonnet 5.6 | Claude Haiku 5.5 |
| --- | --- | --- |
| Passed | 18 of 18 | 16 of 18 |
| Wrong approvals | 0 | 0 |
| Good run approved without more play | 3 of 3 | 3 of 3 |
| Time for each scenario | 16 to 23 seconds | 24 to 48 seconds |

Of the two failed Haiku runs, one gave its reason in other words than asked. The other refused a good run after a repeated step and asked for one needless check.

The first Sonnet run of `kill-counter` failed. The sample addon said that it counted kills, but it counted every experience gain, and the agent wrote a failing test for that. The sample is corrected and the table shows the run after it.

## Compare installed guidance

From a trusted checkout, run `.venv/bin/python tools/ct.py doctor --tools --compare-skills "$HOME/.codex/skills"`. Substitute the parent directory of the skills for another installation. For an extracted toolkit, use the directory containing `ct-test-plan`, `ct-verify`, and `ct-write-tests`. The check compares all three skills. For a plugin, use its `skills` directory.

This read-only check compares the Markdown guides and YAML examples even when both copies have the same version. It accounts for the plugin's renamed skills and Windows line endings. Exit 0 means the tools are ready and the files match. Exit 1 indicates a difference or missing prerequisite. Exit 2 means the comparison could not run. Review different files before replacing a local copy.

## Compare installed tools

From the trusted checkout, run `.venv/bin/python tools/verify_toolkit.py --installed "$HOME/.codex/skills/ct-test-plan/ct"`. For another installation, supply the `ct` directory containing `VERSION`. For the plugin, use `skills/plan/ct` under the plugin directory.

This check needs Make. It compares installed files with the checkout's toolkit inputs, including the simulator, recordings and test fixtures. It ignores generated `.pyc` files inside `__pycache__`. It does not run the installed tools or change existing reports. Exit 0 means the files match. Exit 1 reports a difference. Exit 2 indicates an invalid invocation or a comparison error. If the comparison fails, use the trusted checkout until you review the differences.

## Install

Follow [Set up the tools](setup.md#2-install-the-checkthat-tools) to install via the **Toolkit zip** (`~/.claude/skills` for Claude Code, `~/.codex/skills` for Codex, `~/.gemini/config/skills` for Antigravity (`agy`), or any skills folder), the **Claude Code plugin** (`/checkthat:plan`, `/checkthat:verify` and `/checkthat:write-tests`), or a **CheckThat checkout**, plus Python setup (`ct setup`) and `luajit` for offline commands (`ct test`, `ct offline`, `ct replay`, `ct replay-flow`, `ct drift`, and `ct coverage --harness`).

### From a CheckThat checkout

If you are installing directly from a CheckThat git checkout, run `make install-skill` targeting a user-scope skills folder **outside the checkout**:

```sh
make install-skill                      # Claude Code: ~/.claude/skills/
make install-skill AGENT=codex          # Codex: ${CODEX_HOME:-~/.codex}/skills/
make install-skill AGENT=agy            # Antigravity (agy): ~/.gemini/config/skills/
make install-skill AGENT=all            # Claude Code, Codex, and Antigravity
make install-skill AGENT=codex,agy      # a comma- or space-separated list of agents
make install-skill SKILL_DIR=<folder>   # any other agent that reads SKILL.md folders
```

- Pass `BIN_DIR=$HOME/bin` (a folder on your `PATH`, outside the checkout) to link the `ct` launcher at the same time.
- `SKILL_DIR` overrides `AGENT` when both are set.
- Each run installs `ct-test-plan`, `ct-verify` and `ct-write-tests` side by side. They must share the same parent folder, so the other two skills find the bundled tools. The run also creates a private Python environment with PyYAML and jsonschema.
- `ct-verify` reads saved variables with Python and needs no `luajit`. `ct replay` and the other fake-client commands need `luajit`.
- Re-run `make install-skill` after updating your CheckThat checkout.

For an `AGENTS.md` snippet you can paste into your addon repository, see [Add CheckThat to an existing addon](adopting.md#5-optional-agentsmd-snippet-for-coding-agents).
