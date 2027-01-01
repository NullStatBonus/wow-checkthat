# CheckThat — Coding-agent skills

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

**Visual testing** · [Setup and Playwright MCP commands](visual-setup.md) (Claude Code, Codex, and Antigravity).

Three coding-agent skills automate addon testing workflows. **`ct-write-tests`** writes offline Lua tests (`ct test`), **`ct-test-plan`** drafts validated in-game test plans, and **`ct-verify`** reviews open and finished runs. They are plain `SKILL.md` folders separate from the in-game `/ct` commands.

Ask your agent in plain words: *"write offline tests for this addon"*, *"write a CheckThat test plan for this branch"*, or *"verify my CheckThat run"*.

## `ct-write-tests`

Writes and fixes [`ct test`](addon-tests.md) files for your addon.

- Lists the behaviors a player can see, then writes one test for each.
- Starts from `ct init` and drives the addon through events, slash commands, clicks, typing, combat, and reloads.
- Breaks a scratch copy of the addon to prove that each test can fail.
- Runs Classic Era and WoW Forever and reads the confidence and claim-coverage output.
- Hands visual and live-only checks to `ct-test-plan` (an offline pass does not prove the live game).

## `ct-test-plan`

Inspects your repository first, reuses agreed choices, maps a Plan Blueprint, and drafts validated plan YAML. Specialized guides (`schema-cheatsheet.md`, `plan-shapes.md`, `offline.md`, `revise.md`, `reference.md`) load on demand so the core workflow stays focused.

- **Scopes before drafting.** Puts pure Lua logic into `ct test` ([Test your addon's Lua](addon-tests.md)) or an `offline:` block and keeps in-game steps for what a fake game cannot prove. Never does a blind one-for-one conversion of a manual test document.
- **Plan Blueprint gate.** Maps every scope item or pillar to unit/offline/in-game, auto vs manual, evidence, and clients before writing YAML.
- **Foundation vs. feature plans.** Sets `purpose` on the plan:
  - A **foundation plan** is your release gate: one repeatable, zero-spend check per pillar (8 to 12 steps total) for one character in one location. Keep rare events and optional transactions in a separate live plan.
  - A **feature plan** tests one feature deeply (edge cases, negative cases, combat, or specific characters) when that feature changes.
- **Auto by default, simple steps, and player language.** Defaults to `auto: true` whenever unconditional log lines, facts, or state probes settle a step alone; leaves manual steps only for visuals, sound, or unlogged behavior (ending `expect` with `Press Pass.`). Writes one short active sentence per action/result (<=25 words) or uses a 2–6 item list so the card renders checkboxes, keeping slash commands behind **Run** and never mentioning logs in `expect`. Keeps plans to at most 25 steps and sections to at most 10, splitting larger scopes into a plan set by area.
- **Test settings & recorded mocks.** Recommends a test-settings mode when needed ([Test settings](authoring-plans.md#test-settings)) and prefers recorded CTProbe answers over hand-written mocks ([Record your own calls](offline-and-recordings.md#record-your-own-calls)).
- **Foundation first & rendered cards.** Connects cards to real addon tests and negative controls via [`ct check-plan`](verification.md#check-a-plan-before-handoff) (and [`ct check-plan --visual`](verification.md#verify-the-rendered-handoff) for version 2 plans).
- **Pre-run gate & post-run revisions.** Runs `ct validate`, `ct compile`, `ct replay-flow`, `ct lines`, and `ct offline` before handoff. On failure, classifies plan faults vs addon faults vs unknown, keeps step IDs stable, and tells you whether to `/ct rerun failed` or re-import.
- **Multi-character role sets.** Splits checks needing multiple characters into one plan per role named `<name>.<role>.yaml` (for example `myaddon.bank.yaml` and `myaddon.alt.yaml`), with each preamble naming its partner plans.

## `ct-verify`

Reviews open and finished runs by client, game build, and plan, keeping foundation results separate from optional live observations.

- **Collects and checks health.** Runs `ct collect --plan <plan> --dest evidence` (or reads a `/ct export` string via `ct import-results`) and checks `ct status --dest evidence` before interpreting steps.
- **Reports every verdict and warning.** Runs `ct report --dest evidence --addon-src <addon folder> --plan <plan file>` (or `--expect-version <addon version>`) to flag version mismatches, stale plan digests, contradicted passes, unverified steps, earlier failed attempts, and error call stacks.
- **Deep inspection and comparisons.** Uses `ct show`, `ct diff`, `ct trend`, `ct coverage --evidence`, `ct drift`, and `ct report --format json|junit --strict` as needed (or `ct browse` interactively).
- **Read-only.** Never edits your plan, never modifies addon code, and never writes into the skill folder. Keep `evidence/` out of Git.

For applying the full integration contract to an existing addon, follow [Coding-agent integration](agent-integration.md) with the matching toolkit version, and see [Verify an addon](verification.md) for required scenarios, faults, and handoff checks.

## Install

Follow [Set up the tools](setup.md#2-install-the-checkthat-tools) to install via the **Toolkit zip** (`~/.claude/skills` for Claude Code, `~/.codex/skills` for Codex, `~/.gemini/config/skills` for Antigravity (`agy`), or any skills folder), the **Claude Code plugin** (`/checkthat:plan`, `/checkthat:verify`, and `/checkthat:write-tests`), or a **CheckThat checkout**, plus Python setup (`ct setup`) and `luajit` for offline commands (`ct test`, `ct offline`, `ct replay`, `ct replay-flow`, `ct drift`, and `ct coverage --harness`).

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
- Each run installs `ct-test-plan`, `ct-verify`, and `ct-write-tests` side by side so all three skills share the bundled tools and private Python environment.
- `ct-verify` reads saved variables with Python and needs no `luajit`. `ct replay` and fake-client commands need `luajit`.
- Re-run `make install-skill` after updating your CheckThat checkout.

For an `AGENTS.md` snippet you can paste into your addon repository, see [Add CheckThat to an existing addon](adopting.md#5-optional-agentsmd-snippet-for-coding-agents).

## Verify installed guidance and tools

From a trusted checkout, verify that an installed copy's skill guides and bundled tools match the checkout (even when both report the same version):

```sh
.venv/bin/python tools/ct.py doctor --tools --compare-skills "$HOME/.codex/skills"
.venv/bin/python tools/verify_toolkit.py --installed "$HOME/.codex/skills/ct-test-plan/ct"
```

Substitute the parent directory containing `ct-test-plan`, `ct-verify`, and `ct-write-tests` (or `skills/` for a Claude plugin) for `--compare-skills`, and the `ct` directory containing `VERSION` (or `skills/plan/ct` for a plugin) for `--installed`. Both checks are read-only and exit `0` on match, `1` on difference, and `2` on invalid input or comparison error.

*(Contributors evaluating changes to CheckThat's skills with `evals/run.py` should see [Skill evaluation](maintaining.md#skill-evaluation).)*
