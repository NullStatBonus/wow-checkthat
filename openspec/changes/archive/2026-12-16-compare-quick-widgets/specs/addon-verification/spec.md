## ADDED Requirements

### Requirement: Compare isolated quick widget observations

The maintainer preview SHALL compare the newest quick sample for one client with the same probe in the fake client. It SHALL show both builds and report numeric differences without crediting W23.

#### Scenario: Intermediate cursor movement
- **WHEN** a cursor position differs after two setters but the final position agrees
- **THEN** the preview reports both differences in setter order and exits with a mismatch

#### Scenario: Unexpected fields
- **WHEN** the saved quick sample includes extra fields or nonnumeric results
- **THEN** the preview rejects it without printing those fields
