# Verification field and follow-up reference

Detailed run-record fields, step-accounting edge cases, and follow-up command rules for `ct-verify`.

## Attempt and outcome fields (`schema/run-results.schema.json`)

- Run revisions (`r<N>.json`) need not be contiguous (`r2.json` can be first); always read the highest readable revision.
- A run holds `ct` (major version—refuse any higher major and say so), `formatRev`, `writerVersion` (absent before 0.15.0; treat as unknown), `planDigest`, `targetVersion`, `started`, optional `endedAt`, and optional `categories` / `cat` / `selected`.
- Each attempt holds `claimed`, `by` (`player` or `auto`), `evidence` (`matched`, `contradicts`, `unverified`, or `diagnostic-only`), `outcomes` (one per assertion in plan order: `result`, `why`, `diagnostic`), and `formatRev`.
- From `formatRev` 10 (CheckThat 1.8.0), a finished attempt also records `writerVersion` (plus `finishedWriter` if another version finished it) and `errorCoverage` (`unconfirmed` or `blocked`; absent means confirmed). Flag `errorCoverage` before crediting any "no Lua errors" check, suggest `/ct checkerrors` in game, and note `ct verify-addon --require-error-coverage` and `--require-attempt-writer` when strict gating is needed. See `$CT/docs/results-format.md`.
- Failed/unverified checks also store `kind`, `scope`, `source`, `rule`, `shape`, `window`, `matched`, `hits` (up to 3 `{ n, line }`, plus `item` for sequences or `value` for facts), `stoppedAt`, `observed`, and `trimmed` (text dropped for size, not "nothing matched"). Failed/unverified attempts may also store `excerpt` keyed by log source—quote relevant lines when explaining failures.
- Use the last finished attempt only if the result still stands. A pending step with `reopened` or an earlier finished attempt is awaiting retry; earlier results are history.

## Accounting for every step

Compare the plan's expanded step IDs with the raw run's `steps`, including IDs outside `order`, and report missing records separately. Read `report --format json` step `result` alongside `verdict` and `reason`, plus `verdictCounts` (saved decisions) vs `counts` (evidence-adjusted results). Neither `ok`, a green category, nor `--strict` alone proves full coverage.

- **Complete runs:** A run is complete once every selected, applicable card has `pass`, `partial`, `fail`, or `skip`. Treat it like an ended run for evidence review; never ask for `/ct end` solely to validate completed results. Match `attemptBuilds` by attempt number (flag attempts whose `finishedBuild` differs from `build`).
- **Pending:** No current result. Check for an open attempt, unmet prerequisite, or `awaitingRetry`. Background watchers finish without taking focus; missing positive matches at run end are unverified; `async` passes (`at: "start"`) may read retained lines from earlier sessions.
- **Skipped / Deselected / Inapplicable:** `skip` records a skip decision (cite reason if present); `deselected` means the category was excluded; `inapplicable` means the client or character did not qualify (cite `unmet`). None establishes pass or fail.
- **Partial & absence limits:** Keep `partial` separate. Never infer an event did not occur from a missing line, incomplete log, closed card, or pending/skipped check. Even a passed absence check proves only what its named source recorded within its window (background absence checks settle at run end).

## Follow-up commands and dependencies

Trace section and step `requires`, setup, required addons, character/location, partner roles, and earlier `capture` producers consumed as `{name}`. Reuse valid captures in the same run; a new run needs its own captures. Keep completed checks intact and do not add skipped/deselected categories unless in scope.

- **Open run on the same character:**
  - `/ct run <step id>` jumps to one foreground step; use **Redo this step** only to replace a finished result.
  - `/ct run <category>` adds a needed category or jumps to its first open foreground step.
  - For pending background checks, satisfy prerequisites during normal play and collect before requesting more actions.
  - `/ct rerun failed` reopens selected `fail` and `unverified` steps (misses contradicted `pass` steps); `/ct rerun <category>` also reopens completed steps—recommend either only when the entire scope needs a retry.
- **Ended run (`endedAt`), changed plan, or changed build:** Ended runs are read-only. Start a new run selecting only needed categories and dependencies, using a matching generated `/ct focus` command if available (note whether it came from `--handoff` or `--diagnostic-handoff`; diagnostic guides leave offline verification failed; see `$CT/docs/verification.md` and `$CT/docs/support-rubric.md`).

## Example anonymous summary

> Classic Era, build A. Foundation checks passed 10/10. Of eight live checks, six remain pending and two mail checks were skipped. Mail behavior is unverified. These results do not show whether a mail event occurred. No Forever run was available. Keep the ten passes. If only inbox display is in scope and the run is open, review the skipped `mail.inbox` step in category `mail` with `/ct run mail.inbox`. Choose **Redo this step**. With a character at a mailbox and a message waiting, open the mailbox once. Check that the message appears. The reviewer checks the new attempt for the inbox assertion.
