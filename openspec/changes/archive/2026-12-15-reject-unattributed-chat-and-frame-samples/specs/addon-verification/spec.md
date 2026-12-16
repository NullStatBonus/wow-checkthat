## ADDED Requirements

### Requirement: Unique public chat attribution
Focused play SHALL save public chat only when a single event and first-window line match each other in the same frame. Raw message bodies SHALL remain transient.

#### Scenario: Filtered say before a visible yell
- **WHEN** a say event has no matching output and a yell is visible
- **THEN** the probe records only the yell regardless of which listener ran first

#### Scenario: Ambiguous output
- **WHEN** a line matches two public events
- **THEN** the probe leaves both readings pending

### Requirement: Complete frame observation counts
Frame verification and replay SHALL check the declared total and representative parent frames. Only the documented Forever 71346 legacy pair of 10,710 recorded and 10,732 counted names may differ.

#### Scenario: Truncated observation
- **WHEN** the capture retains the representative child names but loses the rest of the scan
- **THEN** verification and replay reject it
