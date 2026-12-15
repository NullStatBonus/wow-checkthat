## ADDED Requirements

### Requirement: Observe class slot callbacks
The event probe SHALL distinguish glyph use from slot changes and class runes from engraving.

#### Scenario: Explicit snapshots
- **WHEN** the probe changes glyph slots on Era and rune types on both clients
- **THEN** listeners observe the separate glyph use and slot transitions on Era and a rune type update on each client
