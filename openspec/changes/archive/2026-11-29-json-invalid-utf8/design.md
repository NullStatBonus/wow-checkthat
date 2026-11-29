## Decisions

- **One rule in both encoders.** Lua and Python use the same lead and continuation ranges, so the addon and the tools give the same text for the same bytes. Tests feed both the same cases.
- **One byte per U+FFFD.** An invalid sequence gives one U+FFFD per byte, not one per sequence. The rule needs no look-back and a following ASCII byte always survives.
- **Output stays decodable.** The encoder never writes a lone surrogate, so `Json.Decode` reads all that `Json.Encode` writes.

## Non-Goals

- Hardening the decoder (a lone low surrogate in `decString`, `1e9999` in `decNum`). It is optional in #351 and not part of this change.
