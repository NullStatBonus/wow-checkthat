## ADDED Requirements

### Requirement: Dispatch item progress for an unchanged physical item
Level 9 SHALL supply item locations and prior and current values for observed Azerite XP and level changes.

#### Scenario: Replace an equipped item
- **WHEN** a fixture replaces an equipped item with another instance of the same item ID
- **THEN** the first progress snapshot for the replacement establishes a baseline without a progress callback
