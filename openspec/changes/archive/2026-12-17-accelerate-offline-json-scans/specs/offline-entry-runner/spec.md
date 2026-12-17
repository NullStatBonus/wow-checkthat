## ADDED Requirements

### Requirement: Offline snapshot decoding preserves the game codec

The offline snapshot scanner SHALL preserve decoded values, error outcomes and error positions when it accelerates input scanning.

#### Scenario: Brackets and escaped delimiters in strings
- **WHEN** a snapshot string contains a bracket, escaped quote or backslash
- **THEN** the harness returns the same string as the game codec

#### Scenario: Invalid whitespace
- **WHEN** a JSON array contains vertical tab outside a string
- **THEN** both paths reject it at the same position
