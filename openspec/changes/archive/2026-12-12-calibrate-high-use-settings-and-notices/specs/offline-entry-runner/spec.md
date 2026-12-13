## ADDED Requirements

### Requirement: Observable high-use UI state and timing

The level 9 simulator SHALL expose supported settings, notice and aura state changes without a running client.

#### Scenario: Settings navigation

- **WHEN** a test registers a category, adds controls and opens the category
- **THEN** the layout preserves control order and the panel request retains the requested category and element
- **AND** predicates evaluate current values

#### Scenario: Raid messages

- **WHEN** the clock advances after a raid message
- **THEN** the appropriate client slots fade and expire using the simulated clock

#### Scenario: Aura display

- **WHEN** a Forever test sets tooltip styles and formats durations across curve points
- **THEN** the tooltip reflects the style and exact step points select the new interval

#### Scenario: Configured high-use holdout

- **WHEN** source tests are enabled for a client and a headline name used by at least three families lacks a modeled or measured answer
- **THEN** the high-use holdout reports the gap and fails
