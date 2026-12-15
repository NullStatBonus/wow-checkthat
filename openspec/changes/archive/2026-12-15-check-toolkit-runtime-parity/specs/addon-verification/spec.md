## ADDED Requirements

### Requirement: Verify the toolkit runtime before replay

The gate SHALL compare every packaged runtime file and the version stamp against the checkout before launching the pilot. An offline report SHALL leave all pilot observations absent on both clients.

#### Scenario: Same version with changed simulator data
- **WHEN** a toolkit contains a different recording, harness or seeded fixture
- **THEN** the gate rejects the toolkit before launching its runner

#### Scenario: Offline report contains a recorded pass
- **WHEN** an offline report includes a matched live observation despite leaving the step unresolved
- **THEN** the gate rejects that report

#### Scenario: Wrong number of ZIP files
- **WHEN** archive selection finds zero or multiple ZIP files
- **THEN** the gate fails and clears prior handoff artifacts for that mode
