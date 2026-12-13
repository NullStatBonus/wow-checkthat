## ADDED Requirements

### Requirement: Stateful offline user interface controls

Level 9 SHALL use the current UI, collection, social and combat records when resolving supported gameplay controls.

#### Scenario: Layout removal

- **WHEN** the caller reports deletion after saving the updated layout list
- **THEN** no second layout is removed

#### Scenario: Notification consumption

- **WHEN** an addon retrieves the current toast twice
- **THEN** both reads describe the same toast until the caller removes it

#### Scenario: Active cooldown record

- **WHEN** a fixture supplies a cooldown ID with a measured empty idle answer
- **THEN** that ID uses the explicit record until the fixture is cleared

#### Scenario: Restore idle location evidence

- **WHEN** a caller clears explicit indoor or outdoor state
- **THEN** recorded answers are available again with the original template matching rules
