## ADDED Requirements

### Requirement: Gate toolkit publication on both offline modes
The Release workflow SHALL require the extracted toolkit to pass its default and pinned UI checks before publishing the toolkit or plugin.

#### Scenario: Provider regression on a tag
- **WHEN** the default archive passes and the pinned check fails
- **THEN** toolkit and plugin publication stop and game addon publication remains independent

#### Scenario: Inspect a pinned comparison
- **WHEN** the pinned comparison writes a report
- **THEN** the workflow attempts to retain that report separately from the default pilot
