## ADDED Requirements

### Requirement: Verify distributed toolkit contents
CI and release validation SHALL run the two-client offline gate from a fresh extraction of the generated toolkit ZIP. A successful result SHALL include a fresh report with both clients passing and a matching guide and import.

#### Scenario: Missing runtime dependency
- **WHEN** the ZIP lacks a required verifier module available in the checkout
- **THEN** the archive check fails and release validation withholds the toolkit and plugin

#### Scenario: Stale report
- **WHEN** the bundled command exits successfully without a fresh two-client result
- **THEN** the gate fails even if an earlier report passed

#### Scenario: Review evidence
- **WHEN** both simulations pass and the guide and valid import match the report digest
- **THEN** the workflow retains all three files as offline evidence
