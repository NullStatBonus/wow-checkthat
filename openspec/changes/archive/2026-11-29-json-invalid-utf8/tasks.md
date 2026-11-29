## 1. Encoders (#351)

- [x] 1.1 Tests: the same invalid and valid byte cases through `Json.Encode` (`tests/test_json.lua`) and `_sv_enc_string` (`tools/test_ct.py`); confirm they fail first.
- [x] 1.2 `utf8cp` and `_sv_utf8cp` accept only well-formed UTF-8 and give U+FFFD for one byte otherwise.

## 2. Docs

- [x] 2.1 `docs/features.md` and the `## 1.1.2` section of `CHANGELOG.md`.
