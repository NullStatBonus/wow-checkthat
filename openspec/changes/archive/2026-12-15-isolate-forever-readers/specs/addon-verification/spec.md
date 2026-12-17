## ADDED Requirements

### Requirement: Isolated Forever calibration readers
The probe SHALL serialize focused asynchronous readings and associate results with the originating build and character. Verification SHALL distinguish historical tree evidence from current observations.

#### Scenario: Callback after cancellation
- **WHEN** a stopped reader returns late
- **THEN** the probe discards its result and does not advance the batch

#### Scenario: Callback timeout
- **WHEN** a focused asynchronous reader exceeds its deadline
- **THEN** the probe requires a reload before a new scan

#### Scenario: Companion restart
- **WHEN** the load-on-demand companion has only loaded once
- **THEN** the probe requests a reload and leaves the reading open

#### Scenario: Tree observations disagree
- **WHEN** current sessions disagree on the hash or ordered node list for the same tree
- **THEN** verification reports a mismatch
