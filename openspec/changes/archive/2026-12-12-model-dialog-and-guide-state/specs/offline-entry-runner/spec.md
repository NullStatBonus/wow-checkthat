## ADDED Requirements

### Requirement: Connected dialog and guide state

The level 9 simulator SHALL keep popup, chat, backdrop and adventure behavior observable through client-facing methods and fixture state.

#### Scenario: Dialog queue and clock

- **WHEN** a test queues two dialogs and explicitly checks the queue
- **THEN** each check shows at most one dialog and waits for active dialogs to close
- **AND** a dialog hidden by its parent continues to count down once per simulated frame

#### Scenario: Dialog callbacks

- **WHEN** the client-specific definition file fails after writing a callback
- **THEN** the previous callback remains available and the failure is reported
- **AND** successful source callbacks use the live registry and leave the existing popup manager in place

#### Scenario: UI state

- **WHEN** an addon changes a chat tab title or applies and clears a backdrop
- **THEN** built-in frame identity remains stable and the affected texture state follows the backdrop

#### Scenario: Adventure map and journal

- **WHEN** a Forever fixture specifies quest offers and journal pages
- **THEN** accepted offers disappear, pages follow the requested offset and invalid actions do not dispatch
