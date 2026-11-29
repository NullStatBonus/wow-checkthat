## Why

Three tools gaps from review:

- #347: `ct validate` and `ct compile` accept plans that import rejects. Category titles and intros were never checked for Markdown (or converted by `nativize`), and a pattern that reads a capture was measured in characters while the game counts bytes.
- #348: `ct browse` marked the wrong excerpt lines for a `scope: run` check and left out "since the run started". `ct report --format json|junit` dropped `unchecked`, and reading a run did not validate it.
- #353: Windows CI ran only `test_ct.py`, so `test_ct_tui.py`, `test_mutate.py` and `test_sounds.py` never ran there.

## What Changes

- `display_fields` yields category titles (plain) and intros (rich); `validate_captures` measures UTF-8 bytes.
- `ct.py` gains `check_where`, `marks_excerpt` and `unchecked_text`, shared by the report and `ct_tui.py`. `unchecked` joins `CHECK_KEYS` and `outcome_ok` checks it.
- `python-tools.yml` runs `test_*.py`; the three `test_mutate.py` tests that run `luajit` skip without it, as the `test_ct.py` ones do. `mutate.py`'s `register` operator also matches a CRLF line, as a Windows checkout has.
- `ct report --format junit` puts the `unchecked` count in the failure text.

## Capabilities

### Modified Capabilities
- `test-plan-format`: Markdown check covers categories; capture pattern length in bytes.
- `run-verification`: the tools say where a check looked and keep `unchecked`.

## Impact

`tools/ct.py`, `tools/ct_tui.py`, `tools/mutate.py`, `tools/test_ct.py`, `tools/test_ct_tui.py`, `tools/test_mutate.py`, `.github/workflows/python-tools.yml`, `docs/features.md`. Tools only: no addon code, no version bump. Both validation changes refuse only plans the game already refuses on import.
