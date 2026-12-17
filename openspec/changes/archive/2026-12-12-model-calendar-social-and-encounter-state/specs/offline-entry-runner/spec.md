## ADDED Requirements

### Requirement: Activity views and calendar time

The level 9 simulator SHALL resolve supported calendar, PvP, social and encounter queries against current fixtures and virtual time.

#### Scenario: Relative calendar navigation

- **WHEN** an addon moves the displayed month across a year boundary
- **THEN** event and holiday queries resolve the same date and index without modifying the stored event

#### Scenario: Weekly boundary

- **WHEN** virtual time reaches the configured weekly reset
- **THEN** the reset start changes and the countdown begins a new week
