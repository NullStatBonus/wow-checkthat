## ADDED Requirements

### Requirement: Offline client panels and diagnostics
The level 9 runner SHALL preserve failures through stock error observers, limit dump input to data inspection and expose client-specific panel behavior.

#### Scenario: Diagnostic text contains a call
- **WHEN** an addon submits a function call to the dump command
- **THEN** neither mode executes the call and the runner records a default

#### Scenario: Stock error panel observes a failure
- **WHEN** the default handler receives an error after stock panel initialization
- **THEN** the panel groups repeated messages with identical stacks and the runner retains the failure

#### Scenario: Forever rows read fixture state
- **WHEN** an addon updates a collection, tracking or companion row
- **THEN** the row reflects the supplied Forever state without adding those helpers to Era
