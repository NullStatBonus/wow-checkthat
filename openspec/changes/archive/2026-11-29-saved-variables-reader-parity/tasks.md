## 1. Readers (#352)

- [x] 1.1 Tests in `tools/test_ct.py` (`SVReader`): parity cases for dropped children, key collisions and backslash line breaks, a raw CR, and bytecode refused by both Lua tools. Confirmed failing first.
- [x] 1.2 `tools/sv2json.lua` and `tools/ct.py`: children first, one collision rule, backslash line breaks, raw CR fails.
- [x] 1.3 `tools/sv2json.lua` and `tools/replay_sv.lua`: `loadfile(path, "t")`.

## 2. Docs

- [x] 2.1 `docs/tools-guide.md`: the two readers follow one rule for arrays and key collisions.
