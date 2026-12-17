## ADDED Requirements

### Requirement: Source-verified inherited methods
The level 9 runner SHALL bind an inherited packaged method only for an eligible child stub with a matching client, build and parent provider. Inventory results SHALL identify the parent path.

#### Scenario: Child shares its parent's implementation
- **WHEN** a source-installed child method is the same function as its declared parent and the packaged child is a census stub
- **THEN** the matching packaged model operates on the child receiver

#### Scenario: Override or unsupported source
- **WHEN** a child has its own implementation or source loading excludes its definition
- **THEN** the generator omits that inheritance link

#### Scenario: Provider or build drift
- **WHEN** the client, build or parent provider differs from the verified list
- **THEN** the runner preserves the current child method
