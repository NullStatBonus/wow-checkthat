## ADDED Requirements

### Requirement: Level 9 widget state removal
The runner SHALL remove active widget state on a supported clear and withhold modeled status from a generic clear without a matching setter slot.

#### Scenario: Reuse controls
- **WHEN** scripts, a text selection, parent key or button texture are cleared
- **THEN** subsequent events, insertion and reads do not reuse the cleared state

#### Scenario: Clear visual overrides
- **WHEN** fog, slice or radial state is cleared
- **THEN** the affected getters return the initial simulated values without altering unrelated state

#### Scenario: Inherited hook
- **WHEN** a source-verified method is an empty extension hook
- **THEN** the generator excludes it from the inherited methods manifest

### Requirement: Level 9 interactive control state
The runner SHALL maintain consistent playback and callback state for queue controls, tutorial watchers and reward rows.

#### Scenario: Group playback
- **WHEN** a playing animation group receives another true SetPlaying call
- **THEN** the clock continues and the start callback does not repeat

#### Scenario: A control changes state
- **WHEN** a Forever queue changes readiness, a tutorial watcher leaves or a reward row changes data
- **THEN** callbacks and displayed values use current fixture state
