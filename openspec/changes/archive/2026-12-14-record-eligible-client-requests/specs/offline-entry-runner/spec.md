## ADDED Requirements

### Requirement: Eligible requests stay independent of outcomes
Level 9 SHALL record supported item and PvP requests against matching fixtures without granting rewards, consuming items or joining queues.

#### Scenario: Reforge restore
- **WHEN** a test requests restoration on a selected Era item with an existing reforge
- **THEN** the recorded request identifies the item and restore option and leaves the item unchanged

#### Scenario: Configured PvP destination
- **WHEN** a test requests an eligible Forever world battlefield by ID
- **THEN** the request identifies the battlefield and membership stays unchanged

### Requirement: Client-specific queue and kiosk settings
Level 9 SHALL keep queue membership, matchmaking eligibility and kiosk session state independent.

#### Scenario: Era queue snapshot
- **WHEN** a test supplies a queue membership flag on Era
- **THEN** the membership query reflects that flag without adding playlist controls

#### Scenario: Forever experience selection
- **WHEN** a configured BlizzCon fixture selects another supported experience
- **THEN** the local selection changes without starting a session
