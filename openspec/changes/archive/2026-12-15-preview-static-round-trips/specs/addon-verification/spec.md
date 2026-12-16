## ADDED Requirements

### Requirement: Distinguish private static round trips

The private diagnostic SHALL default to comparison against the bundled providers. A static round trip SHALL require explicit selection and never change candidate credit or API surface identity.

#### Scenario: The item binding differs from the bundled provider

- **WHEN** a current capture differs from the bundled item fields
- **THEN** the default preview fails
- **AND** the reviewer may separately test ingestion of the current fields

#### Scenario: A tooltip companion belongs to a different character profile

- **WHEN** the tooltip refresh preview needs companion data and no current companion matches the profile
- **THEN** the comparison rejects the input
