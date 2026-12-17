## ADDED Requirements

### Requirement: Layout controls and action buttons preserve selection and scope

Level 9 SHALL distinguish user selection from internal updates, preserve account and character scope on reload and follow supported action button drag rules on Classic Era and Forever.

#### Scenario: Restore a dropdown selection

- **WHEN** an extra action returns no replacement after the selection was cleared
- **THEN** a valid previous selection is restored without a user load callback

#### Scenario: Change characters and return

- **WHEN** a second character adds an account layout and the first character returns
- **THEN** the first character sees the shared layout and retains the selected character layout at its new position

#### Scenario: Copy an action icon

- **WHEN** a permitted drag starts with an icon selector open
- **THEN** the cursor receives the action and the original slot remains populated

#### Scenario: Load the unsaved changes dialog

- **WHEN** shared dialog setup checks the optional name, scope and accept controls
- **THEN** each absent control remains nil and adds no guessed key

#### Scenario: Reload with a timed map point

- **WHEN** the same character reloads partway through a point countdown
- **THEN** the remaining time reflects elapsed fixture time
