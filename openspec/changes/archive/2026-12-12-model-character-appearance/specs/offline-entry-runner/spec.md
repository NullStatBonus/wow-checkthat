## ADDED Requirements

### Requirement: Appearance records and previews

At level 9 the runner SHALL preserve source identity across equipment and wardrobe views, separate preview choices from committed choices and keep appearance changes local to the simulated client.

#### Scenario: Preview an eligible choice

- **WHEN** a player previews a barber choice and clears the preview
- **THEN** the saved choice and balance remain unchanged

#### Scenario: Insufficient funds

- **WHEN** a selection costs more than the character holds
- **THEN** applying it fails and cancellation restores the last committed choice
