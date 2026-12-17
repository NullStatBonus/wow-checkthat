## ADDED Requirements

### Requirement: Attribute template initialization to the frame creator
The confidence report SHALL exclude synchronous template initialization gaps from a direct test fixture call and retain those gaps for addon-owned frame construction.

#### Scenario: Fixture creates a tooltip
- **WHEN** a test inside the addon or in an external test folder creates a tooltip directly
- **THEN** the standalone fixture's template setup alone cannot lower addon confidence

#### Scenario: Addon constructs a tooltip
- **WHEN** the test calls a named addon helper that creates or tail-returns a tooltip
- **THEN** missing initialization providers remain visible in the confidence report
