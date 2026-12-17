## ADDED Requirements

### Requirement: Diagnostic handoff for assumed behavior
The verifier SHALL offer an explicit diagnostic handoff when scenario-linked typed or chosen defaults are the only offline blockers. It SHALL preserve the original report and failing exit status. It SHALL reuse the focused replay and evidence checks for new runs.

#### Scenario: Default limited to one client
- **WHEN** a passing required scenario on one client uses a default and predicts an unresolved card
- **THEN** the diagnostic guide identifies the assumption and targets the affected client and linked categories with their prerequisites
- **AND** normal handoff and verification still fail

#### Scenario: Missing evidence link
- **WHEN** a default lacks a verified scenario with a predicted card or another offline criterion fails
- **THEN** no diagnostic guide is issued

#### Scenario: Existing matching results
- **WHEN** affected cards already have matching evidence without conflicts
- **THEN** the diagnostic guide does not request the same checks again
