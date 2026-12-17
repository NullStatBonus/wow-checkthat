## ADDED Requirements

### Requirement: Legacy battleground point defaults
Level 9 SHALL return two numeric defaults for GetBattlegroundPoints on both clients without assigning modeled or measured credit.

#### Scenario: Team point query
- **WHEN** the addon queries either team without an override
- **THEN** the default provider returns zero for both current and maximum points and reports the defaulted call
