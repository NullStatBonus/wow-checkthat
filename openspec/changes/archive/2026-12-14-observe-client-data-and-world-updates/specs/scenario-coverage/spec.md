## ADDED Requirements

### Requirement: World and channel notifications reach addon listeners

The observer SHALL drive chunk, far sight and channel updates through state changes on both revisions.

#### Scenario: The channel display changes

- **WHEN** a channel leaves a list with header rows
- **THEN** the addon receives the previous display index and channel name
