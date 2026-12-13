## ADDED Requirements

### Requirement: Level 9 talent and layout changes

The level 9 runner SHALL keep talent frames, edit layouts and settings panels consistent with supplied state across both client tracks.

#### Scenario: An edit changes rank and available currency

- **WHEN** a purchase succeeds or a rollback restores a draft
- **THEN** listeners can read the new values during node and currency callbacks and a failed purchase emits no changes

#### Scenario: A consumer edits a returned talent definition

- **WHEN** a consumer changes a definition, node list or tree record
- **THEN** later reads retain the fixture values

#### Scenario: A visible talent button is released

- **WHEN** the frame releases a button
- **THEN** clear its node mapping and edges before pooling it for reuse

#### Scenario: A template references a method

- **WHEN** an XML global value names a nested method
- **THEN** resolve raw fields without invoking fallback lookups and preserve exact global keys at older levels

#### Scenario: A predicted selection differs from the confirmed result

- **WHEN** the client reports a PvP talent update
- **THEN** discard the prediction and show the confirmed selection

#### Scenario: A player edits a saved layout or pending setting

- **WHEN** the player reverts changes
- **THEN** restore the saved state and refresh dependent controls
