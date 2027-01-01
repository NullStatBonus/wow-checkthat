# CheckThat — Collect evidence

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

After running a test plan in WoW, type `/reload` or log out so the game writes its saved variables to disk. Then use `ct` on your computer to collect runs, verify that the files are healthy, generate reports, compare runs, and check coverage ([Set up the tools](setup.md)).

`ct collect`, `ct status`, `ct report`, `ct show`, `ct diff`, `ct trend`, `ct sv2json`, and `ct import-results` need only Python (no LuaJIT). `ct replay`, `ct offline`, `ct drift`, and `ct capture-drift` need LuaJIT. To judge a plan against a saved-variables fixture or collected run without WoW, see [Check a plan against saved variables](authoring-plans.md#check-a-plan-against-saved-variables).

## Collect, check, and report

Always pass `--plan <plan.yaml>` so CheckThat copies your addon's saved variables alongside `CheckThat.lua`, and `--dest evidence` so evidence stays inside your own workspace (never inside an installed toolkit folder). Keep `evidence/` out of Git.

```sh
ct collect --plan plans/myaddon.yaml --dest evidence
ct status --dest evidence
ct report --dest evidence --addon-src MyAddon --plan plans/myaddon.yaml
```

- **Where `ct collect` looks.** By default, `ct collect` searches the standard WoW install locations for your operating system and prints the folder it uses (if a sibling `shared-addon-resources/saved` folder exists beside the tools folder, it checks that first). Pass `--wow "<game folder>"` (or set `CT_WOW`) to collect both `_classic_era_` and `_forever_` (`WTF` and `Screenshots`), or pass `--src "<WTF folder>"` (or set `CT_WTF`) to read one specific `WTF` folder.
- **Check paths with `ct doctor`.** Run `ct doctor --plan plans/myaddon.yaml` (optionally with `--wow` or `--src`) to see every location `ct collect` checks, which saved-variables files exist with their timestamps, any unrecognized `_flavor_` folders, and why a file might be missing. It reads folder listings and TOC headers only, and exits `1` when `ct collect` would find nothing. Use `ct doctor --tools` to check Python and LuaJIT without checking WoW folders.
- **Which files `ct collect` copies.** With `--plan plans/myaddon.yaml`, `ct collect` copies `CheckThat.lua`, the saved-variables file for the plan's `addon`, and every file defining a `logs.*.global` named in the plan. (Without `--plan`, it copies only CheckThat and its built-in example addons.) Each copied file prints its path, modification time, and age so stale copies stand out. If a global declared in the plan is not found in any saved-variables file, `ct collect` prints a warning on stderr and still exits `0`.
- **Inspect raw SavedVariables (`ct sv2json`).** Run `ct sv2json <SavedVariables/MyAddon.lua>` to parse and print a WoW saved-variables Lua file directly as JSON (never executes code; identical parser to `ct collect`).
- **Complete runs.** The tools treat a run as finished when every selected, applicable card has a `pass`, `partial`, `fail`, or `skip` result. This applies to status, comparisons, trends, coverage, fact replay, and verification. A pending or reopened card still needs a result. Use `/reload` or log out to save; only use `/ct end` to close the run in game.
- **Check evidence health (`ct status`).** Prints one row per run at its newest readable revision: steps completed out of applicable steps, fail/unverified/open counts, age, and estimated export size (`size~` as a percentage of the 2 MB limit). Names any unreadable revision or conflict logged in `evidence/problems.log` (delete that log after reviewing). Add `--json` for JSON output, or `--watch [--interval 5]` to refresh until Ctrl-C (note: `--watch` and `--json` can be combined to stream JSON snapshots on each interval).
  - Exits `0` when every revision is readable and clean; exits `1` if there are no runs, an unreadable revision, a logged conflict, or a run over 80% of the size limit.
- **Generate reports (`ct report`).** Prints a Markdown summary and writes `evidence/REPORT.md`. Each run shows a `result:` line (`ok`, `UNVERIFIED`, or `FAIL` with counts), a step table (`verdict`, `evidence`, attempts, notes), and detailed failure sections including earlier failed attempts of steps that later passed and Lua error call stacks matched by timestamp.
  - `--addon-src <addon folder>` (or `--expect-version <version>`) warns if a run tested a different addon version than your TOC.
  - `--plan <plan.yaml>` warns if a run was executed against an older plan digest.
  - `--failed-only` (Markdown only) shows only runs and steps that failed or are unverified.
  - A clean result can still have outstanding checks. Markdown lists pending and skipped counts; JSON gives each run's saved `verdictCounts` separately from evidence-adjusted `counts`. Match a run to its `planDigest`, `endedAt`, and per-attempt `attemptBuilds` (an attempt whose `finishedBuild` differs crossed a client patch; drift reports `stale-build`).
  - `--strict` exits `1` if any step failed or is unverified, if no runs exist, or if any revision is unreadable (without `--strict`, `ct report` exits `0`).
  - `--format json` or `--format junit` prints machine-readable reports for CI; pass `--out <file>` to write JSON or JUnit to a file (`--out` is ignored for `--format md`, which always writes `evidence/REPORT.md`). Add `--lines` to include deciding log lines and full rule text, and `--stacks` to include error call stacks (omitted by default in JSON/JUnit because stacks can contain local file paths).
- **Inspect one run or step (`ct show`).** Run `ct show <run> --dest evidence` for one run, or `ct show <run> <step> --dest evidence` for every attempt, rule check, deciding log lines, excerpt, and error stack of one step. `<run>` can be a unique prefix or substring of the run ID.
- **Import a shared `/ct export` string (`ct import-results`).** If a tester sent you a `/ct export` string instead of saved variables, add it to your evidence folder with:

  ```sh
  ct import-results "<results string or file>" --dest evidence
  ```

- **Conflicting copies, misfiled revisions, and damaged indexes.** If two copies of a run revision differ, collection and import keep the first and log the conflict in `problems.log`; `ct status` flags conflicts, mismatched run ID/revision filenames, and damaged `refused.json`. Collect authoritative saved variables into a clean folder and keep the original folder for review. Runs from a newer major results format are refused and recorded in `refused.json` until you update your tools ([Results format](results-format.md)).
- **Log excerpt cap.** Each run keeps up to ~60,000 bytes of log lines across failed/unverified attempts; older attempts drop excerpts first while keeping their attempt records.

## Compare runs

```sh
ct diff <run A> <run B> --dest evidence [--format md|json] [--strict] [--include-open]
ct trend --dest evidence [--addon MyAddon] [--title "My plan"] [--by client|character|build|version|target] [--last N] [--format md|json] [--include-open]
```

Both commands read the newest readable revision of each collected run and judge steps the same way `ct report` does (a pass contradicted by a required check counts as a failure).

- **Diff labels.** `regressed` (pass/partial -> fail), `fixed` (fail/unverified -> pass/partial), `newly-unverified` (pass -> unverified), `still-failing`, `not-comparable` (pending, skipped, deselected, wrong client, reopened, or changed step definition), `added`, and `removed`. Exits `0` normally, `1` with `--strict` if any step regressed, and `2` for an unknown, excluded, newer-format, or unfinished run.
- **Trend tables.** Groups runs by addon and plan title into one table (oldest on the left). `--by` labels each column (`version` is CheckThat's version; `target` is your addon's version); `--last N` shows the newest `N` runs. Cells show `P` (pass), `p` (partial), `F` (fail), `U` (unverified), `-` (not run), `~` (changed step), or `?` (unmatched stored plan), marking steps that both passed and failed/went unverified as `flaky`. Exits `2` when no run matches.
- **Unfinished and newer-format runs.** Unfinished runs are skipped unless you pass `--include-open`. A run saved in a newer major format is never read. When plan digests differ, step fingerprints in `planStore` prevent edited steps from reporting as false regressions.

## Coverage of the evidence

```sh
ct coverage plans/myaddon.yaml --addon-src MyAddon --evidence --dest evidence
```

Joins the newest finished run of each plan to your addon's slash subcommands, settings, and spec requirements, marking each covered item `passed`, `failed` (failed or unverified), or `never-run`. See [Check what the plans cover](authoring-plans.md#check-what-the-plans-cover).

## Drift ledger

```sh
ct drift plans/myaddon.yaml --addons . --dest evidence [--tests <addon-folder>] [--expect-version 1.0.0] [--specs <dir>] [--strict] [--require-evidence] [--format text|json]
ct capture-drift plans/myaddon.yaml --addons . --dest evidence [--tests <addon-folder>] [--expect-version 1.0.0] [--specs <dir>] [--format text|json]
```

Compares what a plan's `offline:` block (`offline.predicts`) and/or `ct test` suite (`predicts = { "step.id" }`, passed via `--tests`) predicted against real collected in-game runs on each client (needs LuaJIT). Pass `--specs <dir>` if your plan uses `covers:` outside the nearest `openspec/specs`.

- Prints how many predictions matched per client and one `drift` line for every mismatch (run, step, predicted result, actual result, and offline step/test IDs). Unverified and skipped steps are not compared; `partial` counts as a pass in historical scoring.
- `--expect-version <addon version>` ignores runs from older builds of your addon. `--strict` exits `1` on any disagreement or zero compared steps.
- `--require-evidence` verifies release-grade agreement: every predicted step on every predicted client needs a finished current match against the same compiled plan, addon version, and client census build, with no open conflicts, `selection-conflict`, conflicting revisions, or unreadable revisions. Exits `1` on missing comparisons, disagreements, partial/skipped/contradicted steps, or incomplete checks. JSON format 2 puts historical scores under `flavors` and strict checks under `evidence` (`evidence.complete`, `evidence.rows`, `evidence.conflictingRevisions`).
- `ct capture-drift` lists drifting steps by client (accepting `--expect-version` and `--specs`) and, with `--tests`, suggests one `/ctp record` command per eligible API from that client's test suite (using the same filter as `ct recordings --suggest`).
- A drift line is a lead, not an automatic verdict: it can point to an addon bug that only happens in live WoW, or a difference between the fake client and the real game. If the same step drifts repeatedly on a client, report it as a CheckThat issue.

Maintainer aggregate tools (`ct drift-total`, `ct census-diff`) are documented in [Maintain CheckThat](maintaining.md#verification-internals-report-formats-and-calibration).

## Browse the evidence

```sh
ct browse --dest evidence
```

Opens a read-only interactive terminal viewer (requires Textual; see [Optional: install Textual for `ct browse`](setup.md#optional-install-textual-for-ct-browse)). The viewer reloads automatically when `evidence/` changes (`r` reloads immediately). Without an interactive terminal, `ct browse` prints equivalent `ct status`, `ct report --failed-only`, and `ct show` commands.

| Screen | Shows | Keys |
| --- | --- | --- |
| Runs | Summary strip (failing, unverified, clean) plus any `ct status` problem. Failures first, newest first. | `Enter` opens a run |
| Steps | Run result header, filter status, category chips, and step rows with status, id, category, and reason. | `f` cycles all/fail/unverified, `/` cycles categories, `Enter` opens step, `Esc` goes back |
| Step | Result banner, attempt strip, attempt facts, note, required and diagnostic checks, captured log lines, and error call stacks. | `[` and `]` switch attempts, `Esc` goes back |

Global keys: `e` exports the current view (Markdown, JSON, or JUnit; press `s` to toggle stacks), `c` shows the collect command, `?` shows help, `q` quits. Set `NO_COLOR=1` to disable terminal colors.

## Local paths

Set `CT_WOW`, `CT_WTF`, `CT_SHOTS`, `CT_UI_SOURCE_ERA`, or `CT_UI_SOURCE_FOREVER` in `.ct.env` (git-ignored), `$CT_ENV`, or `~/.checkthat.env`. See the full [Environment variables and `.ct.env` reference](setup.md#environment-variables-and-ctenv).

## Screenshots

Set `screenshot: true` on a step to ask the tester to press Print Screen (CheckThat never captures screenshots itself).

- `ct collect` copies screenshots taken during an attempt's time window from the client's `Screenshots` folder (or `--shots <folder>`).
- `--shot-slack SECONDS` (default `2`) widens or narrows the matching window on both sides.
- Screenshots taken within an hour of an attempt that do not match any step window are counted (`"2 screenshots matched no attempt"`). Pass `--verbose` to list each unmatched file with the nearest step and gap in seconds, or `--all-shots` to copy them to `runs/<id>/unassigned-shots/`.
- If WoW runs over a network mount and screenshots miss their window by a few seconds, `ct collect` prints the gap and suggests a `--shot-slack` value.

## Classic Era per-character saved variables

If your addon stores its debug log in `SavedVariablesPerCharacter` (for example `MyAddonCharDB`), collecting from an account-only folder copy misses it. Point `ct collect` at the full WoW folder (`--wow`) or the client's `WTF` folder (`--src "<WoW>/_classic_era_/WTF"`) so per-character files are included.

## Categories in reports

When a plan uses categories, `ct report` prints a `categories:` line per run showing each category's color (`blue`, `yellow`, `red`, `green`, or `grey`) and completed-over-picked count (or `not picked`). Steps in unpicked categories show as `deselected` and never count as unverified.

## Contributor reference

For maintaining CheckThat's client census manifests, bundled CTProbe recordings, `signatures.json`, or contributing recorded calls back to CheckThat, see [Maintain CheckThat](maintaining.md).
