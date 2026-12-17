## ADDED Requirements

### Requirement: Distinguish critical outcomes and their supporting evidence
The verifier SHALL separate named scenario execution, successful offline checks, conditional dependencies and current live step agreement for each client. An author-supplied answer in a required scenario SHALL prevent an unconditional compatibility claim.

#### Scenario: Controlled answer
- **WHEN** a required scenario passes using a matched mock and all live cards agree
- **THEN** the report retains the assertion result and live evidence but identifies the conditional scenario and withholds verification

#### Scenario: Missing capacity refresh
- **WHEN** only the maximum power changes after a player spends power
- **THEN** each simulator must detect a removed maximum power listener from the resulting stale display

### Requirement: Prove pilot assertions can detect the intended fault
The release pilot SHALL reject a clipped selected label on either horizontal edge and SHALL require independent fault detections in the intended scenario on each client and UI provider.

#### Scenario: Empty replacement assertion
- **WHEN** a broken row escapes its required assertion or fails only at a different assertion
- **THEN** the pilot cannot certify that workflow

### Requirement: Preserve failed runtime observations without credit
The pinned trace SHALL distinguish listener registration, simulator delivery and operation use by client and build. It SHALL retain failed observations on request without granting credit.

#### Scenario: Failed pinned test
- **WHEN** a failed test observes a scoped name and the maintainer opts to retain the diagnostics
- **THEN** the trace returns failure and leaves every candidate for that client unresolved without exposing private failure details
