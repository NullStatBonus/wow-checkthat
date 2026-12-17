## ADDED Requirements

### Requirement: Attribute failed facts to selected steps
Numeric failure extraction SHALL reject a step that conflicts with the recorded selection, category or order before generating a fixture.

#### Scenario: Excluded or duplicated step
- **WHEN** a failed numeric assertion belongs to a step omitted from or repeated in the recorded order, assigned to another category or excluded by the selection
- **THEN** extraction rejects the evidence

#### Scenario: Legacy selection metadata
- **WHEN** a matching finished failure lacks optional category, selection and order fields
- **THEN** the original fact replay checks still apply
