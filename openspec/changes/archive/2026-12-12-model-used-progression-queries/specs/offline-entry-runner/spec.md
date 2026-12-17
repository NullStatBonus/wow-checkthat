## ADDED Requirements

### Requirement: Current character progression and activity data

The level 9 simulator SHALL resolve supported reputation, currency, pet, spell and group finder queries from the active fixture on each client.

#### Scenario: A header above the watched faction collapses

- **WHEN** the visible list moves a watched faction to a new index
- **THEN** the watched ID stays unchanged and the new visible index reports the watch

#### Scenario: A currency section is hidden

- **WHEN** the currency list hides a tracked currency
- **THEN** its ID and backpack queries still return the tracked currency
