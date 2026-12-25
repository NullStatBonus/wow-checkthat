# Collect evidence

After running a test plan in WoW, type `/reload` or log out so the game writes its saved variables to disk. Then use `ct` on your computer to collect runs, verify that the files are healthy, generate reports, compare runs, and check coverage ([Set up the tools](setup.md)).

`ct collect`, `ct status`, `ct report`, `ct show`, `ct diff`, `ct trend`, and `ct import-results` need only Python (no LuaJIT). `ct replay`, `ct offline`, and `ct drift` need LuaJIT. To judge a plan against a saved-variables fixture or collected run without WoW, see [Check a plan against saved variables](authoring-plans.md#check-a-plan-against-saved-variables).

## Collect, check, and report

Always pass `--plan <plan.yaml>` so CheckThat copies your addon's saved variables alongside `CheckThat.lua`, and `--dest evidence` so evidence stays inside your own workspace (never inside an installed toolkit folder). Keep `evidence/` out of Git.

```sh
ct collect --plan plans/myaddon.yaml --dest evidence
ct status --dest evidence
ct report --dest evidence --addon-src MyAddon --plan plans/myaddon.yaml
```

- **Where `ct collect` looks.** By default, `ct collect` first checks `<tools parent>/shared-addon-resources/saved` (that is, `../shared-addon-resources/saved` beside the tools folder) when that folder exists. When it does not, `ct collect` searches the standard WoW install locations for your operating system and prints the folder it uses. Pass `--wow "<game folder>"` (or set `CT_WOW`) to collect both `_classic_era_` and `_forever_` (`WTF` and `Screenshots`), or pass `--src "<WTF folder>"` (or set `CT_WTF`) to read one specific `WTF` folder.
- **Check paths with `ct doctor`.** Run `ct doctor --plan plans/myaddon.yaml` (optionally with `--wow` or `--src`) to see every location `ct collect` checks, which saved-variables files exist with their timestamps, any unrecognized `_flavor_` folders, and why a file might be missing. It reads folder listings and TOC headers only, and exits `1` when `ct collect` would find nothing. Use `ct doctor --tools` to check Python and LuaJIT without checking WoW folders.
- **Which files `ct collect` copies.** Without `--plan`, `ct collect` copies only the saved variables of CheckThat, KeepThat, DontDoThat, and ClosestVendor. With `--plan plans/myaddon.yaml`, it copies `CheckThat.lua`, the saved-variables file for the plan's `addon`, and every file defining a `logs.*.global` named in the plan. Each copied file prints its path, modification time, and age so stale copies stand out. If a global declared in the plan is not found in any saved-variables file, `ct collect` prints a warning on stderr and still exits `0`.
- **Complete runs.** The tools treat a run as finished when every selected, applicable card has a `pass`, `partial`, `fail` or `skip` result. This applies to status, comparisons, trends, coverage, fact replay and verification. A pending or reopened card still needs a result. Use `/reload` or log out to save. Only use `/ct end` to close the run in game. Explicitly ended runs still count as finished. Neither form of completion changes a verdict or supplies missing evidence.
- **Check evidence health (`ct status`).** Prints one row per run at its newest readable revision: steps completed out of applicable steps, fail/unverified/open counts, age, and estimated export size (`size~` as a percentage of the 2 MB limit). Names any unreadable revision or conflict logged in `evidence/problems.log` (delete that log after reviewing). Add `--json` for JSON output, or `--watch [--interval 5]` to refresh until Ctrl-C.
  - Exits `0` when every revision is readable and clean; exits `1` if there are no runs, an unreadable revision, a logged conflict, or a run over 80% of the size limit.
- **Generate reports (`ct report`).** Prints a Markdown summary and writes `evidence/REPORT.md`. Each run shows a `result:` line (`ok`, `UNVERIFIED`, or `FAIL` with counts), a step table (`verdict`, `evidence`, attempts, notes), and detailed failure sections including earlier failed attempts of steps that later passed and Lua error call stacks matched by timestamp.
  - `--addon-src <addon folder>` (or `--expect-version <version>`) warns if a run tested a different addon version than your TOC.
  - `--plan <plan.yaml>` warns if a run was executed against an older plan digest.
  - `--failed-only` (Markdown only) shows only runs and steps that failed or are unverified.
  - A clean result can still have outstanding checks. Markdown lists pending and skipped counts. JSON gives each run's saved `verdictCounts` separately from evidence-adjusted `counts`. The legacy `skipped` total includes pending and deselected checks. An ordered step without a record is unverified.
  - Match a run to its `planDigest` and check `endedAt` when recorded. After a retry, use the step's `attemptBuilds` entries to identify the game build for each recorded attempt. An attempt with a different `finishedBuild` crossed a client update. Drift reports `stale-build` on either build. Repeat only the affected step on one build. Older records may omit these fields.
  - `--strict` exits `1` if any step failed or is unverified, if no runs exist, or if any revision is unreadable (without `--strict`, `ct report` exits `0`).
  - `--format json` or `--format junit` prints machine-readable reports for CI (write to a file with `--out <file>`). Add `--lines` to include deciding log lines and full rule text, and `--stacks` to include error call stacks (omitted by default in JSON/JUnit because stacks can contain local file paths).
- **Inspect one run or step (`ct show`).** Run `ct show <run> --dest evidence` for one run, or `ct show <run> <step> --dest evidence` for every attempt, rule check, deciding log lines, excerpt, and error stack of one step. `<run>` can be a unique prefix or substring of the run ID.
- **Import a shared `/ct export` string (`ct import-results`).** If a tester sent you a `/ct export` string instead of saved variables, add it to your evidence folder with:

  ```sh
  ct import-results "<results string or file>" --dest evidence
  ```

- **Conflicting copies.** If two copies of a run revision differ, collection and import keep the first and record the conflict in `problems.log`. Use `ct status` to locate it. Compare the original exports or saved copies. Keep the original folder for review and collect or import the authoritative evidence into a separate folder. Both `ct drift --require-evidence` and `ct verify-addon` block live verification for logged collisions and conflicting files with the same revision number. For example, `r1.json` and `r01.json` must contain the same exported run. The comparison ignores navigation and open snapshots. An unreadable duplicate also blocks verification. `ct status` identifies the files. Each run and revision pair counts once. Drift JSON format 2 includes `evidence.conflictingRevisions` when conflicts exist.
- **Misfiled revisions.** `ct status` compares each stored run ID and revision number with the collector’s folder and filename. A mismatch counts as unreadable for strict reports, required drift evidence, failed fact extraction and addon verification. Collect the original saved variables into a clean folder. Keep the original evidence for review. Older records can omit these fields.
- **Damaged refusal index.** Collection stops if `refused.json` is unreadable. Restore a known good copy or collect the original sources into a fresh folder. Strict reports and release checks reject the damaged index. An older copy cannot clear a newer refusal.
- **Runs from a newer CheckThat.** If a saved run uses a newer major results format than your tools understand, `ct collect` skips it and records the refusal in `refused.json`, `ct status` lists it, `ct report` warns, and `ct report --strict` fails until you update your tools and re-collect ([Results format](results-format.md)).
- **Log excerpt cap.** Each run keeps up to ~60,000 bytes of log lines across failed/unverified attempts; older attempts drop excerpts first while keeping their attempt records.

## Compare runs

```sh
ct diff <run A> <run B> --dest evidence [--format md|json] [--strict] [--include-open]
ct trend --dest evidence [--addon MyAddon] [--title "My plan"] [--by client|character|build|version|target] [--last N] [--format md|json] [--include-open]
```

Both commands read the newest readable revision of each collected run and judge steps the same way `ct report` does (a pass contradicted by a required check counts as a failure).

- **Diff labels.** `regressed` (pass/partial -> fail), `fixed` (fail/unverified -> pass/partial), `newly-unverified` (pass -> unverified), `still-failing`, `not-comparable` (pending, skipped, deselected, wrong client, reopened, or changed step definition), `added`, and `removed`. Unchanged steps are counted rather than listed. The header shows client, build, character, plan digest, CheckThat version, and tested addon version.
- **Diff exit codes.** Exits `0` normally, `1` with `--strict` if any step regressed, and `2` for an unknown, excluded, newer-format, or unfinished run.
- **Trend tables.** Groups runs by addon and plan title into one table (oldest runs on the left). `--by` labels each run column (`version` is CheckThat's version; `target` is your addon's version). `--last N` shows the newest `N` runs. Cells show `P` (pass), `p` (partial), `F` (fail), `U` (unverified), `-` (not run), `~` (changed step), or `?` (unmatched stored plan). Steps that both passed and failed/went unverified across runs are marked `flaky`. `ct trend` exits `2` when no run matches.
- **Unfinished and newer-format runs.** Unfinished runs are skipped unless you pass `--include-open`. A run saved in a newer major format is never read: `ct diff` refuses it by name (exiting `2`), and `ct trend` skips it and prints a warning.
- **Step comparison across plan edits.** When plan digests differ, CheckThat compares step fingerprints stored in `planStore` so edited steps show as `not-comparable` rather than false regressions.
- **Older runs.** A run saved before CheckThat 0.19.0 does not record the tested addon's version: it shows `?` in `ct diff` and has no label in `ct trend --by target`.

## Coverage of the evidence

```sh
ct coverage plans/myaddon.yaml --addon-src MyAddon --evidence --dest evidence
```

Joins the newest finished run of each plan to your addon's slash subcommands, settings, and spec requirements, marking each covered item `passed`, `failed` (failed or unverified), or `never-run`. See [Check what the plans cover](authoring-plans.md#check-what-the-plans-cover).

## Drift ledger

```sh
ct drift plans/myaddon.yaml --addons . --dest evidence [--tests <addon-folder>] [--expect-version 1.0.0] [--strict] [--require-evidence] [--format text|json]
ct drift-total drift-1.json drift-2.json [--format text|json]
ct capture-drift plans/myaddon.yaml --addons . --dest evidence [--tests <addon-folder>] [--format text|json]
ct census-diff tools/clients/old.json tools/clients/new.json [--format text|json]
```

Compares what a plan's `offline:` block (`offline.predicts`) and/or `ct test` suite (`predicts = { "step.id" }`, passed via `--tests`) predicted against real collected in-game runs on each client (needs LuaJIT).

- Prints how many predictions matched per client and one `drift` line for every mismatch (run, step, predicted result, actual result, and offline step/test ids). Unverified and skipped steps are not compared; `partial` counts as a pass.
- Use `--expect-version <addon version>` to ignore runs from older builds of your addon.
- `--strict` exits `1` when any prediction disagreed with a live run or when zero steps were compared.
- For release checks, run `ct drift plans/myaddon.yaml --addons . --dest evidence --expect-version 1.0.0 --require-evidence`. Each predicted step on each predicted client needs a comparison against the same compiled plan, addon version and bundled client census build. A complete run can supply the required match without `endedAt`. An `open-matched` result alone leaves the step missing. A current open failure, partial result or reopened step blocks agreement even with a finished pass. Untouched deselected steps do not conflict. A result conflicts if the saved category differs from the plan, the category was off, or the step is missing or repeated in the saved run order. Check the latest export for `selection-conflict` or `open-selection-conflict`. Older exports without selection fields remain readable. An unreadable newer revision blocks this check even when an older copy is readable. The last finished attempt supplies the build when present. Older attempts use the run build. A reopened step stays unresolved. A pass cannot override a later unfinished attempt, a different recorded claim or an evidence marker other than `matched`. Stale samples appear separately and cannot fill a missing comparison.
- Strict drift and failed fact replay compare each recorded check kind, source, label and scope with the assertion at that position. Conflicting details prevent credit. Passing checks usually omit these fields. In that case, the compiled plan and assertion order identify the check.
- With `--require-evidence`, the text report shows the evidence result first. It counts each predicted step once per client. A step needs a finished current match and no conflicting current results. Check the overall result for file conflicts and unreadable revisions. The historical comparison below it retains the original scoring rules. JSON keeps the historical scores under `flavors` and current evidence under `evidence`.
- The evidence check exits `1` for missing comparisons, disagreements, partial results, skipped steps, contradictions and absent or incomplete required checks. When a manual step requires both player judgment and assertions, the recorded claim must match the result. An automatic attempt cannot supply that judgment. A player-only observation remains available for manual review. A predicted failure can agree with a measured failure, so check addon test results separately. The historical percentage and `--strict` keep their original rules. With `--format json`, read `evidence.complete` and `evidence.rows` for the new check.
- `ct drift-total` adds up reports that `ct drift --format json` wrote, for example one for each addon version. For each client it counts offline passes that failed in the game, offline failures that passed, partial results and predicted steps without a live result. A partial result is not a pass here. The totals name no addon, plan or step.
- `ct capture-drift` lists drifting steps by client. With `--tests`, it suggests one `/ctp record` command per eligible API from that client's test suite. The calls can come from other steps. Missing globals appear separately. The same filters apply as for `ct recordings --suggest`.
- `ct census-diff` compares two client census snapshots (`tools/clients/*.json`) and reports added/removed functions, namespaces, widgets, enums, CVars (including changed defaults), frames, and templates.
- A drift line is a lead, not an automatic verdict: it can point to an addon bug that only happens in live WoW, or a difference between the fake client and the real game. If the same step drifts repeatedly on a client, report it as a CheckThat issue.

## Browse the evidence

```sh
ct browse --dest evidence
```

Opens a read-only interactive terminal viewer (requires Textual; see [Optional: install Textual for `ct browse`](setup.md#optional-install-textual-for-ct-browse)). The viewer reloads automatically when `evidence/` changes (`r` reloads immediately). Without an interactive terminal, `ct browse` prints equivalent `ct status`, `ct report --failed-only`, and `ct show` commands.

| Screen | Shows | Keys |
| --- | --- | --- |
| Runs | Summary strip (failing, unverified, clean) plus any `ct status` problem. Rows show status mark (`✗ FAIL`, `? UNVER`, `—`), run id, progress, plan, revision, counts, and age—failures first, newest first. | `Enter` opens a run |
| Steps | Run result header, filter status, category chips (`✗` red, `?` yellow, `✓` green, `…` open, `·` empty, `–` not picked), and step rows with status, id, category, and reason. | `f` cycles all/fail/unverified, `/` cycles categories, `Enter` opens step, `Esc` goes back |
| Step | Result banner (warning when evidence overrules a player pass), attempt strip, attempt facts, note, required and diagnostic checks, captured log lines, and error call stacks. | `[` and `]` switch attempts, `Esc` goes back |

Global keys: `e` exports the current view (Markdown, JSON, or JUnit; press `s` to toggle stacks before exporting), `c` shows the collect command, `?` shows help, `q` quits. Set `NO_COLOR=1` to disable terminal colors.

## Local paths

`ct` reads `KEY=VALUE` lines from `$CT_ENV`, `.ct.env` in your current working folder (keep it git-ignored), and `~/.checkthat.env`, in that order. Existing environment variables take precedence over files, and CLI flags take precedence over both:

- `CT_WOW` — WoW install folder (same as `--wow`)
- `CT_WTF` — single `WTF` folder (same as `--src`)
- `CT_SHOTS` — screenshots folder (same as `--shots`)
- `CT_UI_SOURCE_ERA`, `CT_UI_SOURCE_FOREVER` — folders with a local copy of the Blizzard UI source for the offline fake client (optional; [offline and recordings](offline-and-recordings.md#run-blizzards-own-ui-lua-optional))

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
