## ADDED Requirements

### Requirement: Storage, professions, social views and addon privacy

Level 9 SHALL isolate local storage, profession and social state and honor addon table access restrictions.

#### Scenario: Inaccessible namespace
- **WHEN** a dependency queries an addon before its first chunk starts or the target has no opt-in
- **THEN** the addon table remains unavailable

#### Scenario: Reload
- **WHEN** the client reloads after saving addon preferences
- **THEN** saved preferences remain and addon namespaces are recreated

#### Scenario: Social report
- **WHEN** an addon attempts to submit a report
- **THEN** the simulator raises an error without sending anything

#### Scenario: Insufficient refund space
- **WHEN** a local refund needs more bag space than is available
- **THEN** the item stays in inventory
