## ADDED Requirements

### Requirement: Recorded window query fixtures
Level 9 SHALL read trainer requirements by visible index and Forever auction metadata by exact key.

#### Scenario: Recorded window query fixtures
- **WHEN** a trainer row is hidden or a filtered key result is missing
- **THEN** use visible indices and return nil for absent filtered metadata
