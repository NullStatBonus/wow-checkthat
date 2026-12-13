## ADDED Requirements

### Requirement: Stock performance and visibility scripts

With pinned UI source enabled, level 9 SHALL load the client performance tooltip and the Forever splash, frame rate and mode scripts without registering splash menu handlers during loading.

#### Scenario: Detailed tooltip preference enabled

- **WHEN** showNewbieTips is set to 1
- **THEN** the Era performance callback selects the detailed tooltip and Forever selects the short tooltip

#### Scenario: Last mode exits

- **WHEN** the final active UI mode is cleared on Forever
- **THEN** the stock manager clears the roleset filters
