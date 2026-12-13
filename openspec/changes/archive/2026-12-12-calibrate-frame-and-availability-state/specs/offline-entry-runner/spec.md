## ADDED Requirements

### Requirement: Level 9 availability and widget state
Level 9 SHALL distinguish feature availability from fixture contents and classify widget actions that only record calls as defaulted.

#### Scenario: A feature is unavailable
- **WHEN** equipment sets exist but their use is disabled
- **THEN** using a set fails without changing equipment

#### Scenario: A scheduled event request completes
- **WHEN** Forever receives an empty scheduled list
- **THEN** the simulator distinguishes the empty response from missing data

#### Scenario: Visible bars change
- **WHEN** a debug bar hides and anchors update
- **THEN** the UI offset reflects the remaining visible bars and notch preference in both source modes

#### Scenario: A widget records an action
- **WHEN** a widget records a camera action without changing camera behavior
- **THEN** coverage reports a default even if the addon can inspect the call history
