## ADDED Requirements

### Requirement: Report restricted addon calls outside combat
Level 9 SHALL record insecure calls to SetMoveEnabled, SetTurnEnabled, Stuck and PortGraveyard without applying game effects.

#### Scenario: An addon makes a protected call at load
- **WHEN** addon code calls a secure-only function before a hook runs
- **THEN** the next clean check reports the blocked action even if taint is allowed

#### Scenario: Simulated stock caller
- **WHEN** secure stock code calls one of these functions
- **THEN** the result remains unresolved and the harness does not record an addon denial
