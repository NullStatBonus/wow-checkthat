## ADDED Requirements

### Requirement: Class role suggestions
Level 9 SHALL resolve optional LFG class suggestions from unit identity and keep menu visibility, soft suggestions and queue selection independent.

#### Scenario: A menu permits additional roles
- **WHEN** a class has only healer and damage suggestions and soft suggestions are enabled
- **THEN** the tank choice is enabled and the unit role tuple remains false, true, true

#### Scenario: A unit cannot be resolved
- **WHEN** the unit or its class suggestions are missing
- **THEN** the available roles query returns no values
