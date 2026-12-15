## ADDED Requirements

### Requirement: Offline feedback results and matchmaking traces
Level 9 SHALL isolate feedback results from report content and keep matchmaking requests separate from supplied party and queue snapshots.

#### Scenario: Submit a local report
- **WHEN** a hook supplies a successful bug result and submits a report
- **THEN** the hook receives true and the trace stores notification preference without report text

#### Scenario: Respond to a proposed queue
- **WHEN** a Forever hook declines a pending lobby offer
- **THEN** the request records the choice and the queue snapshot remains unchanged

### Requirement: Legacy survey and War Game fixture reads
Level 9 SHALL distinguish unknown lists from explicitly supplied survey labels and War Game rows.

#### Scenario: Read an empty menu
- **WHEN** a hook supplies an empty War Game list and selection zero
- **THEN** both the count and selection return zero
