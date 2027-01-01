# CheckThat — Results format

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

The saved run record is the contract between CheckThat and every tool that reads a run: `ct`, `ct browse`, `ct-verify`, and your own scripts. It uses the same layout in three places: `CheckThatDB.global.runs` in saved variables, the string produced by `/ct export`, and `evidence/runs/<id>/r<revision>.json` after `ct collect`. Its JSON Schema is `schema/run-results.schema.json` (in the repository). For in-game behavior of these fields, see [Feature reference](features.md).

Current: **ct 1, formatRev 10.**

## Two version numbers

| Key | Meaning | Rises when |
| --- | --- | --- |
| `ct` | The **major** version of the record. | A change breaks existing readers: a key is removed or renamed, changes meaning, or a closed list (`verdict`, an outcome's `result`) gains a new value. |
| `formatRev` | The **revision** within a major version. | Every additive change (a new optional key). |

Other stamps on a run record:

- `formatRev` on a run is the newest revision that wrote it. It never decreases if an older CheckThat updates the run.
- `formatRev` on an attempt is the revision that finished that attempt. One run can contain attempts from multiple versions.
- `writerVersion` on a run is the CheckThat TOC `Version` that last updated the run (absent if unknown). On an attempt it is the version that opened the attempt, and `finishedWriter` names the version that recorded the result when it differs.
- `targetVersion` is the TOC `Version` of the addon under test when the run started (absent if unknown; never `"unknown"`).
- `revision` counts updates to one run so newer collected copies can be distinguished from older ones. It is not a format version.

## Rules for a tool that reads a run

1. **Refuse a higher `ct`, or a non-integer `ct`** (`2.0` counts as `2`; `"2"` and `1.5` are refused). An absent `ct` means an early revision-1 run: read it. Check `ct` before reading any other key, and report the file name and version so the user knows to update their tools.
2. **Accept a higher `formatRev`.** Higher revisions only add optional keys. Ignore keys you do not recognize.
3. **A missing key means unknown.** Never treat a missing key as `0`, `false`, or `""`, and do not invent a `formatRev` when none is present.
4. **Accept unknown values in open lists.** `by`, `evidence`, `at`, and `errorCoverage` on an attempt, and `kind` (`"log"`, `"log-sequence"`, `"fact"`, `"state"`, `"snapshot"`), `scope`, and `since` on an outcome, are open lists that may grow without raising `ct`: display unknown values as-is. `verdict` and `result` are closed lists.
5. **Do not assume a key exists from `formatRev` alone.** An attempt can drop text to stay within size limits (`trimmed`), and normalized older runs gain `categories`. Always check for the key you need.
6. **Never write back into a collected run file.**

## What CheckThat does with a run from a newer major

`CheckThatDB.global.dbRev` tracks the saved-table wrapper around runs (not part of a run record and never included in export strings).

When CheckThat loads a saved run with a higher `ct` (or a non-integer `ct`)—for example after downgrading CheckThat—it moves that run out of `runs` into `CheckThatDB.global.future`. It is never counted, displayed, resumed, pruned, or altered, and a chat line at login prints how many runs are held aside. A new run never takes the ID of a held-back run. If the held-back run names a plan digest, that stored plan stays; if it names no plan, every plan stored at that moment stays while plans imported later are pruned as usual. When a CheckThat that reads its major loads later, the run moves back into `runs`, except it never overwrites a readable run with the same ID.

On disk, `ct collect` refuses newer-major runs without storing them and records the refusal in `refused.json`. `ct status` lists the refusal, `ct report` warns, and `ct report --strict` exits `1` until you update the tools and collect a readable revision.

## Revisions

Runs saved before `formatRev` existed have no `formatRev` stamp. The table below summarizes what readers can expect at each revision:

| formatRev | Since | Adds |
| --- | --- | --- |
| 10 | 1.8.0 | On an attempt: `writerVersion` (the CheckThat version when it opened, absent if unknown) and `finishedWriter` (the version at the result, only when it differs or the opening one is absent; `"unknown"` when the opening one is known and the other is not). On a finished attempt: `errorCoverage` (`unconfirmed` or `blocked`; absent means confirmed for formatRev 10 and later). Saved variables only, like `snapshots`: `openCoverage` on an open attempt. |
| 9 | 1.5.0 | An error log position can include `blind: true` if capture was unavailable when it opened (saved variables only). An attempt that crosses a client update keeps its opening `build` and adds `finishedBuild` when the verdict is recorded. Earlier attempts omit this field. Ending the run leaves completed attempts unchanged. |
| 8 | 1.1.0 | `callWait: true` on an attempt whose entry call was refused in combat and has not run again yet. `captures` on a finished attempt with a pass or partial result: `{ name = text }`, the values its passing `capture` checks took (plan revision 4). Absent when none. A later step of the run reads them as `{name}`. |
| 7 | 1.0.0 | `times` in a saved log position (an attempt's or the run's `snapshots`): timestamps of the tail lines of an `entries` log. Saved variables only, like `snapshots`. |
| 6 | 1.0.0 | `ticks` on an attempt (per-action tick timestamp or `false`). `at: "start"` on an attempt judged at run start (`async` step). `unmet` on an inapplicable step record. `unchecked` on a non-passing check when a pattern exceeded its step budget. |
| 5 | 1.0.0 | `since: "run"` on a non-passing check for `scope: run` (`scope` is then absent). `snapshots` on a run in saved variables only (omitted from export strings and finished runs). |
| 4 | 0.20.1 | `macroStale` on a step record: how many times the `CT` macro ran while the card showed another step. Absent means none. |
| 3 | 0.19.0 | `targetVersion` on a run: TOC version of the tested addon at run start. Absent if unknown. |
| 2 | 0.17.0 | `reopened` on a step record: `true` after Undo or rerun reopened a completed step. |
| 1 | 0.15.0 | `formatRev` and `writerVersion` on a run; `formatRev` on a finished attempt. |
| (no stamp) | 0.14.0 | On a non-passing check: `kind`, `scope`, `source`, `label`, `rule`, `shape`, `window`, `matched`, `hits` (up to 3 entries with `n`, optional `item` for sequence checks, `line`, and `value`), `stoppedAt`, `observed`, `trimmed`. |
| (no stamp) | 0.13.0 | `excerpt` on a failed or unverified attempt. |
| (no stamp) | 0.10.0 | `categories` (`{ id, title }` list), `cat`, and `selected`. |
| (no stamp) | before | `kind`, `ct`, `runId`, `revision`, `addon`, `planDigest`, `planTitle`, `client`, `build`, `character`, `started`, `updated`, `order`, `steps`, and per-attempt `n`, `started`, `finished`, `verdict`, `claimed`, `by`, `note`, `evidence`, `outcomes` (`result`, `why`, `diagnostic`). |

Run records also include `current` (the step currently viewed on the card, which browsing changes without bumping `revision`—do not use it to compare revisions), `endedAt` (timestamp set when a run ends explicitly, absent while open), `history` (step IDs in recorded order), `build` on attempts, and `bg` (saved variables only: tracks active background steps while a run is open).

## Privacy

`character` stores `Name-Realm`, so every results string identifies the tester's character and realm. Plan `logs` and failed value checks (`global-value`, `frame-text`, `bind-location`, `cvar-value`, `tooltip-line`, `frame-rect`, `frame-strata`, `frame-texture`, and `snapshot`) can also copy up to 80 characters of observed values into `outcomes[].observed` (the start screen lists checked logs and state probes before a run starts). Failed `money` checks never store the copper amount. A `capture` check copies the value it matched in an addon log into `captures`.

## Other versions

- **Plans** have their own `ct` field and revision (`needs`).
- **Export strings** start with `!CT1!`, which identifies the outer compression/checksum envelope.
- **Addon API** exposes `CheckThat.API_VERSION`, which only increases.
- **Debug log lines** are not a stable contract; read results from the run record, not from `/ct log`.

For contributor rules on bumping `formatRev` or `ct`, see [Maintain CheckThat](maintaining.md#changing-the-run-results-format).
