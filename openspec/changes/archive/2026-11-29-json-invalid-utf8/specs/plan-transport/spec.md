## MODIFIED Requirements

### Requirement: Plans and results use a versioned string
Exported strings SHALL be `!CT1!`, an 8-hex Adler-32 of the canonical JSON, `!`, then base64 of raw-deflate-compressed canonical JSON (sorted keys, ASCII only). Import SHALL reject unknown versions, bad checksums, malformed base64 or JSON, and encoded strings over 120,000 characters, without partial import. A decoded payload SHALL declare `kind` as `plan` or `results`. The JSON encoders in the addon and in `tools/ct.py` SHALL read only well-formed UTF-8 (no overlong form, no surrogate, nothing above U+10FFFF) and SHALL write U+FFFD for each byte of any other sequence, so the text they write always decodes.

#### Scenario: Corrupt string
- **WHEN** a pasted string has a bad checksum
- **THEN** import fails with a message and no state changes

#### Scenario: Round trip
- **WHEN** a plan is decoded, re-encoded, and decoded again
- **THEN** the two tables are deeply equal

#### Scenario: Compiler and addon agree
- **WHEN** the Python compiler encodes a plan
- **THEN** the addon decodes and validates it

#### Scenario: Text cut in the middle of a character
- **WHEN** a string holds a lead byte followed by an ASCII letter, or the bytes of a surrogate
- **THEN** both encoders write U+FFFD for each bad byte, keep the letter, and the addon decodes the result
