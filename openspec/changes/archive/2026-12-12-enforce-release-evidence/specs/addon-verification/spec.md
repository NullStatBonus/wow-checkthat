## ADDED Requirements

### Requirement: Run policy holdouts before publication
Linux CI and release jobs SHALL install the same checksum-pinned policy runner before executing the suite.

#### Scenario: Missing or corrupt policy tool
- **WHEN** download, verification or installation fails
- **THEN** the job stops before publication

### Requirement: Check the packaged pilot against the checkout
The ZIP gate SHALL compare the decoded RowCheck plan, scenarios, event requirements and seeded outcomes against the checkout for both clients. It SHALL reject live verification claims in offline results.

#### Scenario: Missing control
- **WHEN** either client reports success with an absent fault outcome or scenario
- **THEN** the archive fails validation

#### Scenario: Live steps remain pending
- **WHEN** the archive produces an offline report
- **THEN** all applicable steps remain unresolved and the report and both clients have verified set to false

#### Scenario: Failed rerun
- **WHEN** the previous run passed but the next one fails
- **THEN** the previous report, guide and import are absent and any fresh diagnostic report remains available
