## ADDED Requirements

### Requirement: Isolated level 9 harness startup
The harness SHALL support bare widget setup without census frames and preserve the outer client's loader visibility when starting a nested run.

#### Scenario: No game data
- **WHEN** a test creates a level 9 widget client without optional game data
- **THEN** the widget namespace is isolated and startup does not require panel frames or combat audio metadata

#### Scenario: Nested Era client
- **WHEN** a test starts Era after another client hid its loaders
- **THEN** the runner uses the Era readiness provider and restores the previous loader visibility on return or error
