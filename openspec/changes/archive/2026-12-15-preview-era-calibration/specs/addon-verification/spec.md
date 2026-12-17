## ADDED Requirements

### Requirement: Private calibration client isolation

Private replay SHALL identify exactly one supported client from the saved observations and apply that client's required group list. Era comparisons SHALL require the bundled census build.

#### Scenario: Era batch replay

- **WHEN** an Era save contains current observations
- **THEN** Era and Vanilla cases run without requiring Forever-only measurements

#### Scenario: Saved observations span both clients

- **WHEN** the private input includes both Era and Forever
- **THEN** the command rejects the input before replay
