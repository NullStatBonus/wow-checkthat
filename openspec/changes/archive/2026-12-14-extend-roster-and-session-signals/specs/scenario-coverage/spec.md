## ADDED Requirements

### Requirement: Observe session and bonus roll callbacks
The event probe SHALL exercise damage meter resets on both clients and distinguish incoming Forever bonus rolls from simulated rewards.

#### Scenario: An item roll has no currency ID
- **WHEN** a Forever fixture reports an item bonus roll without currency
- **THEN** the addon receives nine arguments with nil at position seven and no inventory award
