## ADDED Requirements

### Requirement: Unknown frame templates limit addon confidence

Level 9 SHALL record missing addon-requested frame templates in chosen defaults and cap the affected client's confidence at PARTIAL.

#### Scenario: Test fixture uses a missing template before the addon
- **WHEN** test setup and later addon code both request the same unknown template
- **THEN** the addon use lowers confidence even if the warning was already recorded

#### Scenario: Missing parent in a virtual definition
- **WHEN** an addon instantiates an XML template that inherits an unknown parent
- **THEN** confidence includes that parent and excludes unused virtual definitions
