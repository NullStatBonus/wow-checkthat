## ADDED Requirements

### Requirement: Item tooltip processor callbacks
The simulator SHALL dispatch matching Forever item and line callbacks in client order, with all-type handlers before specific handlers. Era SHALL keep its item script path.

#### Scenario: Consumed line
- **WHEN** a pre-call consumes a fixture line
- **THEN** the simulator omits the line and its post-calls and processes subsequent lines

#### Scenario: Consumed tooltip
- **WHEN** a tooltip pre-call returns true
- **THEN** no further item or line callbacks run for that invocation

### Requirement: Era player cast fallbacks
The simulator SHALL expose the census player casting and channeling fallback functions on Era and delegate to the corresponding player unit functions.

#### Scenario: Player stops while another unit casts
- **WHEN** the player cast ends while a target is casting
- **THEN** the fallback functions report the same results as the player queries and ignore the target
