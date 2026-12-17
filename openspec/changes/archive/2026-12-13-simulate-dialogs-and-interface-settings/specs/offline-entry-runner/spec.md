## ADDED Requirements

### Requirement: Interface control and startup simulation

The offline runner SHALL use the active event registry and support client-specific control fixtures without executing console input or submitting reports.

#### Scenario: Source replaces a registry before listener registration

- **WHEN** a client registers a one-shot listener with a required payload or waits for several events
- **THEN** the active registry delivers the callback once after its conditions are met

#### Scenario: Supplied interface controls

- **WHEN** an addon updates a dialog, scalable font, report category or console completion
- **THEN** fixture controls reflect the client-specific state transition
- **AND** a direct addon report submission raises the protected call error
