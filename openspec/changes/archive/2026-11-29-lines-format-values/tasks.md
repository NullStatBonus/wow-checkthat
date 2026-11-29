## 1. Placeholder values (#342)

- [x] 1.1 `format_match` proves a line when every character is literal text (3+) or a whole quoted value of the same file for a `%s` or `%q`; `lines_check` computes value positions once per file. Tests in `tools/test_ct.py`, including the false-found cases from review.
- [x] 1.2 `addon_source` drops trailing `--` comments outside strings; test.

## 2. Docs

- [x] 2.1 `docs/authoring-plans.md`: the rule, its limits, and "assert a line from its start".
- [x] 2.2 `docs/agent-integration.md`: doc 5, the misses `ct lines` still has, and the Upgrades row.
- [x] 2.3 Follow-up issue #344 (every literal run of a pattern).
