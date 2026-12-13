## ADDED Requirements

### Requirement: Current activities and atomic transfers

The level 9 simulator SHALL resolve supported mail, loot, map, talent and garrison APIs from current state and preserve items when bag placement fails.

#### Scenario: No room for an attachment or loot

- **WHEN** only part of an item stack fits
- **THEN** the source, destination and cash balance remain unchanged

#### Scenario: Delayed inbox claim

- **WHEN** a different message replaces the original before a pending claim settles
- **THEN** the pending operation cannot claim the replacement

#### Scenario: Reload after collection

- **WHEN** the same character reloads after collecting mail and loot
- **THEN** the credited items and cash persist and the claimed rewards remain unavailable
