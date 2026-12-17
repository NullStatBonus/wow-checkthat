## ADDED Requirements

### Requirement: Level 9 caller attribution
Level 9 SHALL retain caller locations for textures, font strings and lines created through widget methods. Verification SHALL distinguish modeled actions with no return values from defaulted actions.

#### Scenario: Excluded region factory
- **WHEN** an excluded factory creates a region
- **THEN** the source location identifies its first non-excluded caller

#### Scenario: Addon calls modeled and fallback actions
- **WHEN** modeled and defaulted actions both return no values
- **THEN** only the defaulted action receives a default flag
