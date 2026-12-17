## ADDED Requirements
### Requirement: Explain unresolved observations without granting credit
Verification SHALL distinguish a missing record from a recorded verdict and category selection. Only reviewed fields may enter the observation summary. The summary SHALL NOT grant live verification.

#### Scenario: Pending card and omitted category
- **WHEN** a selected card is pending and another was deselected
- **THEN** their observation rows describe different recorded verdicts and selections
- **AND** neither supplies a matched result

#### Scenario: Reopened card
- **WHEN** an open current run awaits a retry
- **THEN** the guide identifies the card and withholds end instructions

#### Scenario: Saved run may predate closure
- **WHEN** all cards match but the export shows an open run
- **THEN** the guide directs the player to confirm the active run or collect the newer closed copy without replaying the checks
