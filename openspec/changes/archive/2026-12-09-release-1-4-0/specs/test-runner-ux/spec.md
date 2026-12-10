# Spec Delta

## ADDED Requirements

### Requirement: Card renders checkboxes for 1-to-6 item Do and Expect lists
The Card SHALL display clickable checkboxes for every item in a 1-to-6 item `action.text` list and every item in a 1-to-6 item `expect` list. Ticking a checkbox SHALL be visual only and SHALL NEVER record a step verdict.

#### Scenario: Expect list renders checkboxes
- **WHEN** the current step has a 2-item `expect` list
- **THEN** the Card renders two checkboxes under Expect, and clicking them does not record a verdict

#### Scenario: Single-item Do list renders one checkbox
- **WHEN** the current step has a 1-item `action.text` list
- **THEN** the Card renders one checkbox under Do

### Requirement: Card skips background steps in navigation
The Card SHALL NOT stop on `background: true` steps during step navigation and SHALL keep them counted in overall run progress.

#### Scenario: Background step does not block the card
- **WHEN** a run contains one background step and one foreground step
- **THEN** the Card opens directly on the foreground step
