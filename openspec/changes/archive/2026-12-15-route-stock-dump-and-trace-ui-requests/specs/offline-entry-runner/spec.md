## ADDED Requirements

### Requirement: Stock dump handler with a data-only formatter
The level 9 loader SHALL preserve both stock dump handlers' warning checks and use only the existing offline formatter.

#### Scenario: Function text supplied
- **WHEN** an enabled stock dump handler receives a function expression
- **THEN** the formatter reports unsupported input without invoking the function

### Requirement: Local Forever UI requests
Level 9 SHALL expose item interaction attempts, visible quest faction reward processing and subscription prompt responses without simulating service completion.

#### Scenario: Item replaced after selection
- **WHEN** the selected slot contains another item at request time
- **THEN** the harness records no request for the replacement

#### Scenario: Subscription response
- **WHEN** an explicit prompt receives a valid response enum
- **THEN** the harness records the prompt and response without opening a store or browser
