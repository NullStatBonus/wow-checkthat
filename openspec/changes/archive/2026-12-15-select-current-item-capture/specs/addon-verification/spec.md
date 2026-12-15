## ADDED Requirements

### Requirement: Build-specific item capture selection
The offline client SHALL select exactly one complete I6 capture from the active build before overlaying item fields.

#### Scenario: Earlier capture retained
- **WHEN** the bundle contains one current complete capture and an older capture
- **THEN** only current fields apply

#### Scenario: Unusable current data
- **WHEN** current data is missing, incomplete or ambiguous
- **THEN** normal addon runs keep the base item data without a historical overlay
