## ADDED Requirements

### Requirement: RowCheck viewport and packaged inputs
The offline RowCheck scenario SHALL require a visible selected row within the vertical viewport on both clients. Toolkit verification SHALL compare the packaged pilot code, manifests, plan, tests and scenario requirements with the checkout before execution.

#### Scenario: Offset conceals a clipped row
- **WHEN** the offset is correct but the selected row extends below the viewport
- **THEN** the scenario fails before live comparison

#### Scenario: Packaged requirements omit an assertion
- **WHEN** one client loses a required check in the package
- **THEN** verification stops before running the pilot
