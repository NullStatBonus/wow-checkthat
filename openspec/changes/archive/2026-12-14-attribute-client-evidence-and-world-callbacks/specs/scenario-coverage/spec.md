## ADDED Requirements

### Requirement: Attribute evidence to the target revision
Inventory reports SHALL provide a comparison by client and build with census membership, provider class, reviewed probe status, live result and deferral recorded independently.

#### Scenario: A fixture belongs to a different build
- **WHEN** the captured build differs from the selected census build
- **THEN** the comparison flags the mismatch and omits the live result

#### Scenario: Shared code references a client-specific query
- **WHEN** a name appears in only one selected census
- **THEN** the other client shows absent membership without inheriting the provider or observed values
