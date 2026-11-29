## 1. Every literal run (#344)

- [x] 1.1 `literal_runs` returns every run in order; a capture's bounds take no quantifier; tests.
- [x] 1.2 `lines_check` checks every run in order on one source line, with format tokens, quoted values and a leading tag; fills `partial` and, with `all_runs`, `missing`; tests that fail before the fix.
- [x] 1.3 `ct lines` prints `partly found`, takes `--all-runs` and gives the alternation hint; CLI test of the exit codes.

## 2. Docs

- [x] 2.1 `docs/authoring-plans.md` and the `ct-test-plan` skill describe `partly found`, `--all-runs` and the alternation hint.
