## ADDED Requirements

### Requirement: Stock asynchronous requests
Level 9 with matching UI source SHALL support the stock asynchronous request factory through simulated events and timers.

#### Scenario: A request stops
- **WHEN** a request completes, expires or is cancelled
- **THEN** it ignores further response events and cannot time out again until restarted

### Requirement: Isolated legacy API providers
The loader SHALL evaluate the selected compatibility files under their own startup conditions and fill only unresolved census globals.

#### Scenario: A legacy alias points to an existing namespace function
- **WHEN** no provider already answers the global and the alias target has an installed provider
- **THEN** the alias uses the target function and its coverage classification

#### Scenario: A file fails or a target is a stub
- **WHEN** the script fails or copies an unresolved function
- **THEN** the failed script exports nothing and the unresolved alias gains no behavior credit
