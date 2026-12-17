## ADDED Requirements

### Requirement: Character sheet and interaction feedback

Level 9 SHALL read statistics and interaction feedback from current character state.

#### Scenario: Restricted statistics
- **WHEN** Forever restricts statistics
- **THEN** each restricted attack power result is secret and health regeneration stays readable

#### Scenario: Macro feedback
- **WHEN** a macro receives an explicit feedback association
- **THEN** its query reflects the association without running the macro

#### Scenario: Filtered recipes
- **WHEN** Era filters hide recipes above a selected recipe
- **THEN** selection follows the same visible recipe

#### Scenario: Charter purchase
- **WHEN** an eligible character buys a charter at a configured registrar with sufficient money and space
- **THEN** the bag receives the named charter and the balance decreases by the price
