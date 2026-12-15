## ADDED Requirements

### Requirement: Attributable account and interaction observations
The catalog listener SHALL distinguish incoming account export results from local store operations and retain separate triggers for interaction closure.

#### Scenario: Duplicate purchase
- **WHEN** the probe requests an already purchased item before refunding it
- **THEN** the listener attributes the transaction error to the repeated request

#### Scenario: Runeforge departure
- **WHEN** the Forever probe closes a Runeforge interaction locally and leaves another through a snapshot
- **THEN** both triggers appear for the close event and the event counts once
