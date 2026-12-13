## ADDED Requirements

### Requirement: Attached scroll views and client control fixtures

The offline runner SHALL bind grid rows to visible provider data and model supplied client controls on supported clients.

#### Scenario: Grid changes range

- **WHEN** an addon appends grid rows and scrolls to the end
- **THEN** the last row exposes its data and the first offscreen row leaves the active range

#### Scenario: Client controls consume fixture state

- **WHEN** an addon supplies channel controls, Edit Mode settings or Forever tracker blocks
- **THEN** selection, visibility or block layout follows the supplied state
- **AND** the inventory distinguishes modeled behavior from measured evidence
