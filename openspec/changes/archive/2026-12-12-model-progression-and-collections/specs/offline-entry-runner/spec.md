## ADDED Requirements

### Requirement: Progression and collection queries

At level 9 the runner SHALL resolve supported currency, collection, quest and spell queries from fixture records on each client.

#### Scenario: Failed transfer
- **WHEN** a currency transfer exceeds the available balance or destination cap
- **THEN** neither balance changes and no transaction is added

#### Scenario: Filtered collection
- **WHEN** a test hides an owned toy from the visible list
- **THEN** a direct lookup still reports ownership

#### Scenario: Indexed progression views
- **WHEN** a fixture supplies quest log entries or spell book slots
- **THEN** supported indexed queries use the matching view and direct queries retain their IDs
