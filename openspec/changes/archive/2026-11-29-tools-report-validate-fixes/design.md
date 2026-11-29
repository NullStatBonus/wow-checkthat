## Decisions

- **Same error text.** The capture length message still says "characters", word for word with `Plan.lua`, so the two give the same reason; only the measure changes to bytes, which is what `Plan.lua`'s `#p` already counts.
- **One helper for scope.** `check_where` and `marks_excerpt` live in `ct.py`; `ct_tui.py` already imports it, so the viewer and the report cannot drift again.
- **Skip, not exclude.** `test_mutate.py` tests that start `luajit` skip when it is missing, like the `test_ct.py` ones, so Windows CI can run `test_*.py` like the Makefile and Linux CI.

## Non-Goals

- Widening the Windows CI path filters (#208 chose them for cost).
