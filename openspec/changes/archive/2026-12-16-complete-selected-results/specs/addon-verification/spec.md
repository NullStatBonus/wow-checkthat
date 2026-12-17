## MODIFIED Requirements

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
- **WHEN** every selected card has a matching pass without an end time
- **THEN** the guide requires no closure or replay of these cards

### Requirement: Reconcile pending cards with independent observations

The handoff SHALL limit continuation to unresolved checks without an unopposed matching result. A current pending card with conflicting category or order data SHALL require review even when another run passes.

#### Scenario: Split finished and pending observations
- **WHEN** an open run includes a pending check already matched in a finished run and a second unresolved check
- **THEN** the guide lists only the second check for continuation

#### Scenario: A new probe arrives before a run closes
- **WHEN** all checks match in a complete run without an end time on the simulator build and the probe reports a newer build
- **THEN** the guide reports the calibration gap and withholds verification and repeat checks

### Requirement: Confirm run completion before collection

A nonempty run SHALL count as complete when every selected applicable card has Pass, Partial, Fail or Skip. Explicit closure SHALL remain supported. Verification SHALL check evidence independently. The addon SHALL show completion without requiring closure.

#### Scenario: The original character is unknown
- **WHEN** an incomplete run needs another result
- **THEN** the guide points to Past runs and Open run without printing a character name

#### Scenario: A selected card is reopened
- **WHEN** a tester reopens a completed card
- **THEN** its earlier result cannot complete the run until the tester records another result

#### Scenario: A completed run includes a skip
- **WHEN** a selected card has Skip and the other cards have Pass
- **THEN** the run is complete and the skip supplies no pass credit
