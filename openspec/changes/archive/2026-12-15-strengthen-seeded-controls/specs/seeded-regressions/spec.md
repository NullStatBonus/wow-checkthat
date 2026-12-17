## ADDED Requirements

### Requirement: Verify control quality and assertion origin
The runner SHALL require HIGH confidence for clean controls and an uncaught failure of the expected equality check for each seeded fault on each client.

#### Scenario: Exception imitates a failed check
- **WHEN** addon code throws the expected diagnostic without failing the named equality check
- **THEN** the runner rejects the detection

#### Scenario: Interaction and background faults
- **WHEN** an overlay intercepts pointer focus or an item request fails
- **THEN** controls check the resulting hint and request state and detect the corresponding defects

#### Scenario: Duplicate evidence
- **WHEN** a background, replacement or restored run receives the same report twice
- **THEN** the clean control fails
