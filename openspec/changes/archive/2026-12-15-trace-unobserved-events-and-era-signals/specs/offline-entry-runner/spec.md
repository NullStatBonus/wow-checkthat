## ADDED Requirements

### Requirement: Era role and bonus roll notifications
Level 9 SHALL expose Era bonus roll messages and active group role changes from configured snapshots.

#### Scenario: New dominant talent tree
- **WHEN** a different tree leads in spent points within the same Era group and the explicit role changes without a selected specialization override
- **THEN** the event supplies the group and new role after the state change

#### Scenario: Bonus roll result with no currency
- **WHEN** a fixture reports an item result without a currency ID
- **THEN** the nine positions retain the absent seventh field and no reward is granted
