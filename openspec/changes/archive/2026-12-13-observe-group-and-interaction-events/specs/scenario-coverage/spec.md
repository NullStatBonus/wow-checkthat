## ADDED Requirements

### Requirement: Group and interaction event observations
The delivery fixture SHALL exercise group roles, role polls, ready checks, difficulty changes, quest offers and acceptance, failed purchases, merchant close, random rolls, action bar changes and spirit release on both clients.

#### Scenario: Actions remain distinguishable
- **WHEN** the fixture attempts an unaffordable purchase and closes the merchant
- **THEN** the report attributes the error to the purchase and the close callback to closing the merchant
