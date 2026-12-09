# Tasks

- [x] 1.1 Add the `deferrals` fact and G10 (#432); verify with a facts test and a rule test, and the G0 shape check of each element
- [x] 1.2 Add `.githooks/pre-commit`, `.githooks/pre-push`, `tools/gates.py pre-push` and `make hooks` (#430); verify with tests for a deleted ref, a push without and with a stamp, and a terminal commit through the hooks
- [x] 1.3 Document the fact, G10 and the hooks in `docs/maintaining.md` and `AGENTS.md`
- [x] 1.4 Break each new behavior once and see its test fail; restore it and see the tests pass
- [x] 1.5 Fix the review findings: "Goals / Non-Goals" headings, wrapped bullets, `- None.`, code fences, `python` fallback; tests for several refs, a tag, the base put back, no merge base and the pre-push hook through `git push`
