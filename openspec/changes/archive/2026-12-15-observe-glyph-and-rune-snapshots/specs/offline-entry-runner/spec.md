## ADDED Requirements

### Requirement: Explicit glyph and rune slot transitions
Level 9 SHALL compare supplied slots without adding client APIs.

#### Scenario: Era glyph changes
- **WHEN** two explicit Era glyph slot maps differ
- **THEN** listeners receive additions, replacements and removals in slot order independently of spell use

#### Scenario: Restricted Forever rune payloads
- **WHEN** rune type and readiness change with all secrets enabled on Forever
- **THEN** both rune events carry secret arguments and GetRuneType stays unavailable
