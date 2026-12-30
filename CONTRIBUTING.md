# Contributing

Thanks for helping. CheckThat tests World of Warcraft Classic Era and Forever addons in two ways: fast offline Lua tests in a fake client (`ct test`, `ct offline`), and an in-game addon (`/ct`) that walks a tester through test plans and records evidence for review.

## Ways to help

- **Report a bug.** Type `/ct debug on`, reproduce the issue, then type `/ct log`, copy the report (`Ctrl+A`, `Ctrl+C`), and attach it to a GitHub issue with your client (Classic Era or WoW Forever) and CheckThat version (`/ct version`).
- **Translate.** Read [docs/localization.md](docs/localization.md).
- **Fix or build something.** For anything bigger than a small fix, open an issue first so we agree on the approach.

## Setup

1. Install Python 3 and LuaJIT ([Set up the tools](docs/setup.md)). On Windows, LuaJIT installs with `scoop install luajit`; `make` still needs WSL or Git Bash.
2. Set up the tools, then choose the check for your stage. PR CI runs `make ci`. See [the testing rules](docs/maintaining.md#running-the-tests) for full Linux coverage and release verification.

   ```
   python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
   make test-fast FOCUS=test_plan.lua  # during development, select only the affected test file
   make ci       # routine Linux checks and the packaged toolkit smoke test
   make verify-release  # only before a release tag
   make check    # TOC, embeds and version checks; CI and the release workflow run the same
   make verify   # make test and make check, then a stamp of the tested tree (build/verify.json)
   make gates    # the change rules (policy/gates.rego) on your branch against main
   ```

   `make gates` and the rule tests need [conftest](https://www.conftest.dev/install/) (`brew install conftest` on macOS). Without it, `make test` skips the rule tests with one line.

3. In game, `/reload` after a change, and `/console scriptErrors 1` so errors show as popups.

## How changes are made

Behavior is specified in `openspec/specs/`. A change to behavior goes through an OpenSpec change under `openspec/changes/` (proposal, design, spec deltas, tasks), is implemented against its tasks, and is archived when done. Archiving applies the deltas to the main specs and bumps the version. Bug fixes that restore specified behavior can skip the proposal; add a test that fails without the fix.

The change rules (version bump, changelog, tests, additive schemas, no active OpenSpec change) are checked by `make gates` and by the `gates` CI job on each pull request. See [Change gates](docs/maintaining.md#change-gates).

For a UI change, include the player task, an interactive example and evidence for the affected behavior. The local UX guidance and test paths in the repository’s `AGENTS.md` under “Addon UX” are sufficient for contributing.

## Code

- **Match the surrounding code**: naming, comment density and idiom. Keep changes small and focused.
- **Keep the game out of the logic.** `CheckThat/Model/` is plain Lua with no client calls. All client API reads go through `CheckThat/Core/Adapter.lua`, wrapped in `pcall`.
- **Never automate input.** See `AGENTS.md`.
- **Write tests** for every behavior change in `tests/` (one `test_<module>.lua` per module).
- **New files** go in both TOC files in the same order. `make check` fails if they differ.
- **Plain language.** Player-facing text has no internal terms. See `DESIGN.md` and `docs/localization.md`.

## Plans

Plans live in `plans/*.yaml` and follow `schema/test-plan.schema.json`. `tools/ct.py validate` checks one; `make build` compiles them to import strings.

To draft a plan for a change or review finished runs, use the `ct-test-plan` and `ct-verify` skills in `skills/ct-test-plan/` and `skills/ct-verify/`. Run `make install-skill` to install both skills side by side into `~/.claude/skills/` (set `AGENT=codex`, `AGENT=agy`, or `AGENT=all` for Codex and Antigravity user-scope installs, `SKILL_DIR` to use another folder outside this checkout, and `BIN_DIR=$HOME/bin` to link the `ct` launcher). The install copies a full bundle of the tools and addon into `ct-test-plan/ct/` and creates a private Python virtual environment with PyYAML and jsonschema. Re-run `make install-skill` after updating your checkout; see [Plan skills](docs/skills.md).

## Versions and releases

- Bump `## Version:` in **both** TOC files to the same value when addon code under `CheckThat/` changes and specs are applied. Follow semantic versioning (patch for a fix, minor for a new capability or player-visible feature, major for a breaking change to saved settings or data). Changes that touch only tools, tests, skills, docs, or CI do not bump the version.
- Add a `## X.Y.Z` section to `CHANGELOG.md`.
- Releases are tagged `vX.Y.Z` on the commit that carries the bump; see `docs/publishing.md`. Maintainers publish.
- For maintaining CheckThat's own plans, client census, bundled recordings, run-results format revisions, and built-in log sources, see [Maintain CheckThat](docs/maintaining.md).

## Commits and pull requests

- One logical change per commit. Subject line in the imperative, under about 70 characters; name the new version in a release commit.
- In the pull request, say what changed, why, and how you tested it. Include screenshots for anything on a settings page.
- Before opening a PR, confirm focused tests and required local checks passed and you have not committed secrets, saved variables or screenshots.
- Be kind in reviews. Disagree about the change, not the person.

## License

By contributing you agree that your contribution is licensed under the project's license (see `LICENSE`).
