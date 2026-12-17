## ADDED Requirements

### Requirement: Named Blizzard UI providers on every load
The test and offline commands SHALL enforce pinned UI source and check each requested --ui-helper name on every load when supplied.

#### Scenario: Partial source installation
- **WHEN** a load installs other Blizzard providers but lacks a requested helper
- **THEN** the command fails and identifies the missing name and load number
