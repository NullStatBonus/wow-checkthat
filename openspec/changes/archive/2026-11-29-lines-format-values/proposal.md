## Why

#342: `ct lines --strict` reports a real line as not found when the addon writes it with a format string whose literal text is under 8 characters, such as `Log("popup: %s", kind)` for `popup: cancel`, or `"... -> %s"` for `-> flagged`. DontDoThat's three plans miss 1, 8 and 2 lines this way, so `--strict` exits 1 on code that is right.

## What Changes

- `ct lines` also counts a format-string line as found when every character is proven: at least 3 from the format string's own text, and each `%s` or `%q` printing a whole string (3+ characters, no conversion) quoted in the same file. The old rule (8 literal characters and half the line) stays.
- A value quoted only in another file, or nowhere, a value for `%d`, and free placeholder text next to a value prove nothing, so `"%s %s"` plus `"flagged"` does not prove `popup: flagged`.
- Trailing `--` comments no longer count as source.
- `docs/agent-integration.md` rises to doc 5: the misses `ct lines` still has, and "assert a line from its start, not a fragment of its end". `docs/authoring-plans.md` says the same.
- Follow-up #344: `ct lines` checks only a pattern's longest literal run.

## Capabilities

### Modified Capabilities
- `plan-replay`: lines built from format strings.

## Impact

`tools/ct.py` (`format_match`, `format_tokens`, `quoted_values`, `value_starts`, `strip_comment`, `lines_check`), `tools/test_ct.py`, `docs/authoring-plans.md`, `docs/agent-integration.md`. Tools and docs only: no addon code, no version bump. A line found before is still found, unless the only proof was a trailing comment.
