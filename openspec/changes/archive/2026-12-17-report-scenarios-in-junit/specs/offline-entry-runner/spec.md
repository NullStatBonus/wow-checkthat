## ADDED Requirements

### Requirement: Expose scenario coverage and confidence separately in JUnit

JUnit output SHALL include suite properties for required scenario statuses and audited confidence levels per client without adding tests.

#### Scenario: Both clients verify the same scenario
- **WHEN** a required scenario passes for Era and Forever
- **THEN** each client has its own scenario status and its own confidence property
