## ADDED Requirements

### Requirement: Read the static talent flag independently of eligibility
The trait collector SHALL read the exceptional flag from the position defined by the returned talent layout and omit player ranks.

#### Scenario: Twelve-result talent layout
- **WHEN** talent result seven is true and result ten is false
- **THEN** the harvested exceptional flag is false

#### Scenario: Older talent layout
- **WHEN** the legacy layout supplies the exceptional flag at position seven
- **THEN** the harvest keeps the flag from position seven
