## ADDED Requirements

### Requirement: Account and activity evidence uses addon callbacks

The event observer SHALL exercise supported account, duel, activity and scenario changes through fixture transitions and client calls.

#### Scenario: Scenario completion

- **WHEN** a Forever scenario moves from incomplete to complete
- **THEN** the addon receives one completion callback with reward quest, experience and money
