## ADDED Requirements

### Requirement: Exercise the active chat reader in calibration
Chat calibration SHALL dispatch simulated messages through the focused play reader on Forever and the general scene reader on Era. Synthetic sender colors SHALL come from the corresponding client census.

#### Scenario: Focused matching stops recording
- **WHEN** a simulated Forever message and its chat line fail to pair in focused play
- **THEN** calibration fails even if the general reader would accept the line

#### Scenario: A recorded sender color belongs only to another client
- **WHEN** the sender color has no matching class in this client census
- **THEN** calibration rejects the sample
