## Why

The JSON encoders in `CheckThat/Model/Json.lua` and `tools/ct.py` (#351) read UTF-8 by lead byte only. Invalid bytes gave lone surrogates that `Json.Decode` rejects, and a stray lead byte swallowed the ASCII after it. In Python a lone surrogate crashed `cmd_census`. Game text is valid UTF-8, so only text cut in the middle of a character is affected.

## What Changes

- Both encoders accept only well-formed UTF-8: leads C2-DF, E0-EF and F0-F4 with 80-BF continuation bytes, no overlong form, no surrogate, at most U+10FFFF.
- Any other byte sequence gives U+FFFD for one byte, and the encoder moves on one byte.
- Tests in `tests/test_json.lua` and `tools/test_ct.py` run the same byte cases through both encoders.

## Capabilities

### Modified Capabilities
- `plan-transport`: the encoded JSON always decodes again.

## Impact

`CheckThat/Model/Json.lua`, `tools/ct.py`, `tests/test_json.lua`, `tools/test_ct.py`, `docs/features.md`, `CHANGELOG.md`. Addon code changed, so this ships with the 1.1.2 section. Valid UTF-8 encodes as before; only output for already-corrupt bytes changes.
