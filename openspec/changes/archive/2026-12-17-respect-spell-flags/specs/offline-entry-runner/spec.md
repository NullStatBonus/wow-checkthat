## ADDED Requirements

### Requirement: Player spell flags
Level 9 SHALL use explicit player spell flags for spell usability, passive, helpful and harmful queries and preserve the argument count on recorded fallback.

#### Scenario: Insufficient power
- **WHEN** a previously usable spell gains the noMana flag
- **THEN** a SPELL_UPDATE_USABLE handler reads false and true from C_Spell.IsSpellUsable

#### Scenario: Recorded lookup
- **WHEN** no harmful flag applies and the caller passes only a spell identifier
- **THEN** the recording lookup receives that single argument
