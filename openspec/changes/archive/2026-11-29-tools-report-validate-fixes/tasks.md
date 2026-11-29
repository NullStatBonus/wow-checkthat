## 1. Validate gaps (#347)

- [x] 1.1 `display_fields` yields category titles and intros; test that validate rejects and `nativize` converts them.
- [x] 1.2 `longest()` measures UTF-8 bytes; test with a two-byte letter at the limit.

## 2. Report and viewer (#348)

- [x] 2.1 Shared `check_where`/`marks_excerpt` in `ct.py`, used by `ct_tui.py`; TUI test for a run-scoped check.
- [x] 2.2 `unchecked` in `CHECK_KEYS`, validated in `outcome_ok`, shown by the report and the viewer; tests.

## 3. Windows CI (#353)

- [x] 3.1 `python-tools.yml` runs `test_*.py`; `test_mutate.py` luajit tests skip without it; the suite passes with no `luajit` on PATH.

## 4. Review fixes

- [x] 4.1 `report_junit` puts the `unchecked` count in the failure text; test.
- [x] 4.2 `mutate.py`'s `register` operator matches a line that ends in CRLF, so `test_mutate.py` passes on a Windows checkout; test with CRLF files.
- [x] 4.3 A category Markdown error names the category and field, as `Plan.lua` does.

## 5. Docs

- [x] 5.1 `docs/features.md`: capture length in bytes, what the tools show.
