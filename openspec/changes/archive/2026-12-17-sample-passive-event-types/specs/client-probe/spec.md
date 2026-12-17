## ADDED Requirements

### Requirement: Passive event signature sampling
The development probe SHALL collect only counts of ordered argument types for the selected events after explicit opt-in. The comparison SHALL use the matching census build and exclude injected callbacks.

#### Scenario: Callback with a secret and a trailing nil
- **WHEN** a watched event carries a secret followed by nil
- **THEN** the signature counts both positions without storing the secret value

#### Scenario: Session ends
- **WHEN** the listener stops or the UI reloads
- **THEN** saved counts remain available and new events require fresh opt-in

#### Scenario: No corresponding simulator transition
- **WHEN** a captured event appears only through an injected notification
- **THEN** the comparison flags missing independent simulation and grants no credit
