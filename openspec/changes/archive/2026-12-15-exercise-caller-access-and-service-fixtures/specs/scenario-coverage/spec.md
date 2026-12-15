## ADDED Requirements

### Requirement: Isolated offline housing event observation
The observer SHALL distinguish the incoming housing item notification from callbacks driven by simulated service operations.

#### Scenario: Fixture visit
- **WHEN** the observer enables a housing fixture and exercises ownership, tracking, favor, visiting and editing
- **THEN** it records the delivered callbacks, counts the acquisition notice as inbound only and resets the fixture
