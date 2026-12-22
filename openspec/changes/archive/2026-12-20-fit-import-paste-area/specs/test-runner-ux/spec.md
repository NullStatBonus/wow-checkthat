## MODIFIED Requirements

### Requirement: Import screen offers recent plans
The "Import a plan" window SHALL offer a paste box and a "Choose a plan" dropdown. This list SHALL show "CheckThat self-test (built-in)" first, then up to eight recent plans, newest first, without duplicates or missing plans. Choosing a recent plan SHALL make it current, open the checklist with Start run and move it to the front of recent plans. The paste box SHALL receive the space below the selector and gap. Resizing SHALL keep the draft and actions available.

#### Scenario: Pick a recent plan
- **WHEN** the player opens Import a plan and chooses a plan from the dropdown
- **THEN** the window opens with that plan ready and no string is pasted

#### Scenario: No history
- **WHEN** no plan was imported before
- **THEN** the dropdown lists only the built-in self-test

#### Scenario: Paste a long plan
- **WHEN** a player pastes a long plan and enlarges the import window
- **THEN** the editor uses the additional space, keeps the draft and scrolls the text inside the editor
- **AND** Import and Cancel stay available below the text

#### Scenario: Earlier shared library loads first
- **WHEN** a prior minor 17 copy ignores the requested editor height
- **THEN** the player can still use the smaller editor, cancel a draft or submit a valid plan
