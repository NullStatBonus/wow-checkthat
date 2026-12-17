## ADDED Requirements

### Requirement: Client collection and calendar snapshots

Level 9 SHALL keep direct collection identities independent of filtered positions, calendar changes local to the run and pet action selection separate from round outcomes.

#### Scenario: Select a new front pet

- **WHEN** a valid pet switch is selected in a battle snapshot
- **THEN** the selected action records the new index and the active index still reflects the supplied snapshot

#### Scenario: End the battle

- **WHEN** the fixture clears the active battle
- **THEN** team state clears and ability definitions remain available
