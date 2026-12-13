## ADDED Requirements

### Requirement: Idle inventory regression evidence
The offline inventory tests SHALL compare each query on each captured build with its reviewed result class and retain return counts and primitive types.

#### Scenario: A matched result becomes an assumed default
- **WHEN** the offline simulator returns the same primitive through a default
- **THEN** the query no longer counts as a verified match and the regression test identifies the change

#### Scenario: An observed method is missing on both sides
- **WHEN** the query is absent from a client and the corresponding simulated build
- **THEN** its absence is checked separately from matched results

### Requirement: Calibrated idle state
Level 9 SHALL model widget sets, variable readiness, chat restrictions, wardrobe capacity and macro queries using the corresponding client data and explicit fixture state.

#### Scenario: A callback waits for variables
- **WHEN** saved variables load during a simulated login
- **THEN** queued callbacks run once before player login

#### Scenario: A restricted send
- **WHEN** an addon sends a message on a restricted realm
- **THEN** the simulated sent list remains unchanged

#### Scenario: A character macro stays in place
- **WHEN** an account macro is removed
- **THEN** the character macro retains its name and icon at its character index
