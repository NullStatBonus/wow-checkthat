## Why

#342: `ct lines --strict` reports a real line as not found when the addon writes it with a format string whose literal text is under 8 characters, such as `Log("popup: %s", kind)` for `popup: cancel`, or `"... -> %s"` for `-> flagged`. DontDoThat's three plans miss 1, 8 and 2 lines this way, so `--strict` exits 1 on code that is right.

## What Changes

- `ct lines` counts a placeholder's text as proven when the whole text equals a quoted string (3 characters or longer, no format conversion) in the same file as the format string. The floor stays: 8 proven characters, and half the line.
- A value quoted only in another file, or nowhere, proves nothing, so a short prefix with free text still reads as not found.

## Capabilities

### Modified Capabilities
- `plan-replay`: lines built from format strings.

## Impact

`tools/ct.py` (`format_match`, `quoted_values`, `lines_check`), `tools/test_ct.py`, `docs/authoring-plans.md`, `docs/agent-integration.md`. Tools and docs only: no addon code, no version bump. `ct lines` only finds more lines; a line found before is still found.
