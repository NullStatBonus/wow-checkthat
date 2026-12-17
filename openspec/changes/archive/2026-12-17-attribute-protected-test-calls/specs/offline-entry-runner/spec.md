## ADDED Requirements

### Requirement: Preserve evidence through protected test calls
Level 9 SHALL attribute an addon query when a test callback directly uses pcall on an addon function that tail-calls the query.

#### Scenario: Protected addon call
- **WHEN** a test passes an addon function to pcall and it directly returns an unsupported or measured answer
- **THEN** the recorder includes the answer once and preserves the protected call results

#### Scenario: Protected test setup
- **WHEN** the test passes a client API directly to pcall
- **THEN** the call contributes no addon evidence
