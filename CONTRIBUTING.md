# Contributing

Thanks for helping make CheckThat better for World of Warcraft Classic Era and WoW Forever addon authors. CheckThat combines fast offline Lua tests (`ct test`, `ct offline`), browser UI verification (`ct test --render`, `ct check-plan --visual`), and an in-game runner (`/ct`) that guides manual checks and collects evidence.

Start with [Architecture](docs/architecture.md) for a 2-page map of the addon layers, fake-client simulator, CLI tools, and quality gates.

## Ways to help

- **Report a bug or simulator mismatch.** Use the GitHub issue templates: **Bug report** for addon or CLI errors (run `/ct debug on`, reproduce, copy `/ct log`, and attach client + `/ct version`), or **Simulator mismatch** when `ct test` behaves differently from live WoW.
- **Share game recordings.** Help calibrate Classic Era and WoW Forever API behavior with CTJournal ([Share how the game answers](docs/journal.md)) or share safe CTProbe recordings via `ct recordings --contribute`. Never upload personal SavedVariables, character names, chat text, or private screenshots.
- **Add cookbook recipes or improve docs.** Real-world Classic Era / Forever patterns belong in [Testing cookbook](docs/recipes.md).
- **Translate the in-game addon.** See [Localization](docs/localization.md).
- **Fix a bug or build a feature.** For changes larger than a small fix, open an issue first so we agree on scope and backward compatibility.

## Setup

1. Install Python 3.9+ and LuaJIT ([Set up the tools](docs/setup.md)). On Windows, LuaJIT installs with `scoop install luajit`; `make` needs WSL or Git Bash.
2. Create a local virtual environment and install dependencies:

   ```sh
   python3 -m venv .venv
   .venv/bin/pip install -r requirements.txt -r requirements-tui.txt
   ```

3. Optional: install [conftest](https://www.conftest.dev/install/) (`brew install conftest` on macOS) to run `make gates` and `make test-rego` locally. Without it, `make test` skips the policy rule tests with one line, and GitHub CI still checks them on your pull request.
4. During development, run focused tests for what you changed rather than the full suite:

   ```sh
   make test-fast FOCUS=test_plan.lua                  # one Lua test file
   luajit tests/run.lua test_plan.lua "my test name"   # one Lua test by name
   .venv/bin/python tools/run_py_tests.py test_ct.Validate  # one Python test class
   make check                                          # TOC, embeds, LibThatThat, version, Lua 5.1 globals
   make ci                                             # routine checks + packaged toolkit smoke test
   make gates                                          # OPA change gates (policy/gates.rego) against main
   ```

5. To test `CheckThat/` addon changes in game, copy or symlink `CheckThat/` into `_classic_era_/Interface/AddOns/CheckThat` and/or `_forever_/Interface/AddOns/CheckThat`, run `/console scriptErrors 1`, and `/reload` after edits.

## Outside contributors vs. maintainers

**Outside contributors:** You do **not** need to write an OpenSpec proposal (`openspec/changes/`) or bump the addon version / `CHANGELOG.md`. Open an issue for larger changes, write focused tests, verify the checks below, and open a pull request directly. Maintainers handle OpenSpec archiving, TOC version bumps, `CHANGELOG.md`, and releases on merge.

*(Note: `AGENTS.md` contains repository automation rules for coding agents and maintainer release workflows. Human contributors can stay in this guide, [Architecture](docs/architecture.md), and [Maintain CheckThat](docs/maintaining.md).)*

## Automated checks and PR gates

Knowing CheckThat's automated checks up front avoids surprise CI failures on your pull request:

| Area touched | What CI checks | How to stay green |
| --- | --- | --- |
| **`CheckThat/` (addon Lua/XML)** | `make check`, `tests/test_layers.lua`, `tests/test_locale.lua`, `tools/check_ltt.py`, gate **G6** | Keep all WoW API calls in `CheckThat/Core/Adapter.lua` (`pcall` + `issecretvalue`); keep `Model/` pure Lua; use whole-sentence `L["..."]` keys; use public `LibThatThat-1.0` controls (no raw `AceGUI`/`AceConfigDialog`/`StaticPopup_Show`/`UIDropDownMenu_Initialize` or raw `EditBox`/`Slider`/`CheckButton`/`ScrollFrame`/`UIPanelButtonTemplate` in host Lua); list new files in **both** TOCs in identical order; add/update a test file in `tests/test_*.lua` or `tools/test_*.py` (gate G6). |
| **Simulator (`tests/harness.lua`, `tests/fake_*.lua`, `docs/contracts*.md`)** | Frozen level 9 contract, `tools/test_ctprobe_gaps.py`, `tools/coverage.py --check-base` | Add new simulator fidelity at level 10/11 unless fixing a bug in level 9; document author-visible simulator changes in [Offline test changelog](docs/offline-changelog.md); any Lua comment or contract line saying *chosen*, *guessed*, *unmeasured*, *not measured*, or *pending measurement* must reference a tracked gap ID (e.g., `(gap M7)`) from `tools/ctprobe/gaps.json`; do not drop offline API coverage below the base branch. |
| **Top-level repo files** | `PackageRoot` test in `tools/test_ct.py` | Add any new non-dot top-level file or directory to `ignore:` in `.pkgmeta` so CurseForge/Wago packaging never ships repo tooling inside the WoW addon folder. |
| **Docs & skills (`README.md`, `docs/`, `skills/`)** | `ToolkitLinks`, `SkillText`, `SkillFlags`, `NamedTools`, `AgentContract`, `tests/test_readme.lua`, `tests/test_docs_settings.lua` | Keep every relative link and `#anchor` valid inside the built toolkit zip (`make build-toolkit`); add any new author doc under `docs/` to `CT_DOCS` in `tools/test_ct.py`; never name unrelated WoW testing tools in `README.md` or `docs/*.md` (other than `docs/contracts.md`); keep slash commands in sync with [Commands](docs/commands.md) and settings with [Settings](docs/settings.md). |
| **Schemas (`schema/*.json`)** | Gate **G7** (`policy/gates.rego`) | Change versioned schemas only by addition (optional keys). Removing, renaming, or narrowing keys requires a major version bump and explicit approval. |
| **Process & versions (`policy/gates.rego`)** | Gates **G0–G10** (`make gates`) | Leave `openspec/changes/` empty (G1), leave TOC versions and `CHANGELOG.md` unchanged in external PRs (G2–G5, G8), update `docs/commands.md` / `docs/settings.md` when slash commands or defaults change (G9). |

## Code conventions

- **Match the surrounding code:** naming, comment density, and plain Lua 5.1 style (CheckThat scans all addon code with `tools/lua51_check.lua` so LuaJIT-only syntax never slips into WoW).
- **No input automation:** never automate protected actions or execute imported plan data as Lua.
- **Backward compatibility:** saved variables, `!CT1!` plan strings, run records, census manifests, and `ct` CLI flags/outputs stay compatible with earlier versions. Add a regression test reading the older shape whenever a format changes.
- **Plain language:** player-facing text avoids internal terms and uses clear, short sentences (see [Localization](docs/localization.md) and `DESIGN.md`).
- **Keep private data out of Git:** never commit raw `SavedVariables`, debug dumps with character names or chat text, or unredacted screenshots. Anonymize any derived fixture.

## Plans and coding-agent skills

CheckThat's own plans live in `plans/*.yaml` and follow `schema/test-plan.schema.json` (format 1) or `schema/test-plan-v2.schema.json` (format 2). Validate with `ct validate` and compile with `make build`.

The `ct-write-tests`, `ct-test-plan`, and `ct-verify` skills live in `skills/`. Run `make install-skill` to install them into `~/.claude/skills/` (set `AGENT=codex`, `AGENT=agy`, or `AGENT=all`, `SKILL_DIR` for a custom folder outside this checkout, and `BIN_DIR=$HOME/bin` to link `ct`). See [Coding-agent skills](docs/skills.md).

## Versions and releases

- Maintainers handle version bumps and releases (external PRs should leave TOC versions and `CHANGELOG.md` untouched).
- When addon code under `CheckThat/` changes, maintainers set the same `## Version:` in both TOC files, update `checkthat:` in [Agent integration contract](docs/agent-integration.md) (gate G5), add a `## X.Y.Z` section to [Changelog](CHANGELOG.md) (gates G3–G4), and tag `vX.Y.Z` ([Publishing](docs/publishing.md)). Changes touching only tools, tests, skills, docs, or CI do not bump the version.

## Commits and pull requests

- One logical change per commit, with an imperative subject line under ~70 characters.
- In the pull request description, explain what changed, why, and which tests you ran. Include before/after screenshots for UI or settings changes.
- Confirm focused tests and `make check` / `make ci` pass before opening the PR.
- Follow our Code of Conduct (`CODE_OF_CONDUCT.md`) and report security issues privately (`SECURITY.md`).

## License

By contributing, you agree that your contribution is licensed under the project's [MIT License](LICENSE).
