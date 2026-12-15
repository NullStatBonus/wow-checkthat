## ADDED Requirements

### Requirement: Unit feedback and explicit action failures
Level 9 SHALL signal combo target, temporary health, encounter and chat layout changes and support explicit screenshot and Forever talent commit failures.

#### Scenario: Combo points follow the selected GUID
- **WHEN** a fixture moves combo points to a different GUID
- **THEN** the addon receives a combo target change and reads zero points on the former target

#### Scenario: A staged commit fails
- **WHEN** an editable Forever config with staged changes requests a failed commit
- **THEN** the addon receives the config ID and can roll back the draft
