
## MODIFIED Requirements

### Requirement: The start flow offers categories
The Plans page and the card start screen SHALL list each category of the chosen plan with a checkbox in plan order, all checked, with its step count. Start run SHALL be off, with a line saying why, when none is checked. A plan with one category SHALL show no list. The card start screen SHALL list up to eight categories inline. A plan with more SHALL show a Choose categories button that opens a window with the same checkboxes, fourteen rows at a time, scrolling with the mouse wheel and with page buttons. The Plans page SHALL list twenty-four categories at a time with page buttons when the plan has more. Both lists SHALL change the same picked set.

#### Scenario: Pick two
- **WHEN** the tester clears two checkboxes and selects Start run
- **THEN** the run starts with the other categories picked

#### Scenario: None picked
- **WHEN** the tester clears every checkbox
- **THEN** Start run is off and a line says "Select at least one category."

#### Scenario: Thirty categories on the card
- **WHEN** a plan has thirty categories and the tester selects Choose categories
- **THEN** a window lists fourteen with page buttons, and a box cleared there is also cleared on Plans

#### Scenario: Thirty categories on Home
- **WHEN** a plan has thirty categories
- **THEN** Plans lists twenty-four, and Next page shows the other six
