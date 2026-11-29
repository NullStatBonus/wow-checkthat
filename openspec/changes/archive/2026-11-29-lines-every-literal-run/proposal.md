## Why

#344: `ct lines` checks only the longest literal run of a plan `pattern`. For `^items: vendor .* %-> flagged$` it checks `items: vendor ` and never `-> flagged`, so the line counts as found through an unrelated literal in another file, and a plan whose second half the addon no longer writes still passes `--strict`. A pattern such as `^popup: (cancel|allow)$` is reported missing with no hint why.

## What Changes

- `literal_runs` returns every literal run of a pattern in order; `literal_run` is its longest. A capture's `(` and `)` take no quantifier, so `(x)-?` keeps `x` as a run.
- `ct lines` still decides found or not found by the longest run, as before. For a pattern with two or more runs it also looks for one source line that holds every run in order. A format conversion on that line stands for the pattern's wildcards (and may print a value quoted in the same file), and a leading `[tag]` may be a quoted tag in that line's file.
- A pattern found by its longest run but not by every run is printed as `partly found`. It stays found, so the summary and the exit code do not change. The new `--all-runs` flag counts it as not found (and `--strict` then exits 1).
- A pattern that is not found and has a `(a|b)` group gets a hint: Lua patterns have no alternation.

## Capabilities

### Modified Capabilities
- `plan-replay`: `ct lines` checks every literal run of a pattern.

## Impact

`tools/ct.py`, `tools/test_ct.py`, `docs/authoring-plans.md`, `skills/ct-test-plan/SKILL.md`. Tools only: no addon code, no version bump.
