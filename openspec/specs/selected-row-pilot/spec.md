# selected-row-pilot Specification

## Purpose
Demonstrate observation beyond offline state tests.

## Requirements

### Requirement: Separate state from appearance
The example SHALL restore the selected row across reload and require a player verdict on its visibility.
#### Scenario: Reload with last row selected
- **WHEN** the tester selects the last row and reloads
- **THEN** the addon restores its index and scroll offset and the player judges the visible label
#### Scenario: End of run
- **WHEN** the run ends
- **THEN** the temporary view disappears
#### Scenario: Missing or automatic claim
- **WHEN** the facts pass but a manual player step lacks a matching player claim or attributes it to automation
- **THEN** the required evidence gate reports the step as unverified
