# Plan skills

Two coding-agent skills help you draft CheckThat plans and review finished runs: **`ct-test-plan`** and **`ct-verify`**. They are plain `SKILL.md` folders separate from the in-game `/ct` commands.

Ask your agent in plain words: *"write a CheckThat test plan for this branch"*, or *"verify my CheckThat run"*.

## `ct-test-plan`

Interviews you one question at a time and drafts a plan one step at a time.

- **Scopes before drafting.** Puts pure Lua logic into `ct test` ([Test your addon's Lua](addon-tests.md)) or an `offline:` block and keeps in-game steps for what a fake game cannot prove. Never does a blind one-for-one conversion of a manual test document.
- **Foundation vs. feature plans.** Sets `purpose` on the plan:
  - A **foundation plan** is your release gate: one step per pillar (8 to 12 steps total) for one character of any class in one location.
  - A **feature plan** tests one feature deeply (edge cases, negative cases, combat, or specific characters) when that feature changes.
- **Player language and sizing.** Writes action text in plain player terms (keeping slash commands behind **Run**) and writes `expect` around what appears on screen—never what gets logged. Keeps plans to at most 25 steps and sections to at most 10, splitting larger scopes into a plan set by area.
- **Test settings.** Recommends a test-settings mode when a plan depends on specific addon settings ([Test settings](authoring-plans.md#test-settings)).
- **Simple steps by default.** Drafts one action and one expected result per step unless you ask for a compound step.
- **Recorded mocks.** In `offline:` blocks, prefers real recorded API answers over hand-written mocks, and guides you through recording missing calls with CTProbe (`/ctp record <call>`; see [Record your own calls](offline-and-recordings.md#record-your-own-calls)).
- **Pre-run gate.** Runs `ct validate`, `ct compile`, `ct replay-flow`, `ct lines`, `ct offline`, and a card-level review before handing over a plan, fixing every finding first.
- **Post-run revisions.** Classifies failing steps into plan faults, addon faults, or unknown; edits only plan faults; keeps step IDs stable (`ct diff` tracks steps by ID); and tells you whether to `/ct rerun failed` or import the updated plan.
- **Multi-character role sets.** Splits checks needing multiple characters into one plan per role named `<name>.<role>.yaml` (for example `myaddon.bank.yaml` and `myaddon.alt.yaml`), with each preamble naming its partner plans.

## `ct-verify`

Reads finished in-game runs back against your plans and summarizes the evidence.

- **Collects and checks health.** Runs `ct collect --plan <plan> --dest evidence` (or reads a `/ct export` string via `ct import-results`) and checks `ct status --dest evidence` before interpreting steps.
- **Reports every verdict and warning.** Runs `ct report --dest evidence --addon-src <addon folder> --plan <plan file>` (or `--expect-version <addon version>`) to flag addon-version mismatches, tool-version mismatches, stale plan digests, contradicted passes, unverified steps, earlier failed attempts, and error call stacks.
- **Deep inspection and comparisons.** Uses `ct show`, `ct diff`, `ct trend`, `ct coverage --evidence`, `ct drift`, and `ct report --format json|junit --strict` as needed. You can also inspect `evidence/` interactively with `ct browse` (optional; requires Textual).
- **Read-only.** Never edits your plan, never modifies addon code, and never writes into the skill folder. Keep `evidence/` out of Git.

## Install

Follow [Set up the tools](setup.md#2-install-the-checkthat-tools) to install via the **Toolkit zip** (`~/.claude/skills` for Claude Code, `~/.codex/skills` for Codex, or any skills folder), the **Claude Code plugin** (`/checkthat:plan` and `/checkthat:verify`), or a **CheckThat checkout**, plus Python setup (`ct setup`) and `luajit` for offline commands (`ct test`, `ct offline`, `ct replay`, `ct replay-flow`, `ct drift`, and `ct coverage --harness`).

### From a CheckThat checkout

If you are installing directly from a CheckThat git checkout, run `make install-skill` targeting a skills folder **outside the checkout**:

```sh
make install-skill                              # Claude Code: ~/.claude/skills/
make install-skill SKILL_DIR=~/.codex/skills    # Codex: ~/.codex/skills/
make install-skill SKILL_DIR=<folder>           # any other agent that reads SKILL.md folders
```

- Pass `BIN_DIR=$HOME/bin` (a folder on your `PATH`, outside the checkout) to link the `ct` launcher at the same time.
- Each run installs both `ct-test-plan` and `ct-verify` side by side (they must share the same parent folder so `ct-verify` finds the bundled tools) and creates a private Python environment with PyYAML and jsonschema.
- `ct-verify` reads saved variables with Python and needs no `luajit`. `ct replay` and the other fake-client commands need `luajit`.
- Re-run `make install-skill` after updating your CheckThat checkout.

For an `AGENTS.md` snippet you can paste into your addon repository, see [Add CheckThat to an existing addon](adopting.md#5-optional-agentsmd-snippet-for-coding-agents).
