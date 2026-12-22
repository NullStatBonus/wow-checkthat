## MODIFIED Requirements

### Requirement: Run menu control
The card header SHALL show a visible "Menu" control with a dropdown arrow and a hover highlight while a run is active. The whole control SHALL open the menu. The control SHALL NOT say "Run", which names only the button that runs a step's commands. The menu SHALL list "Import...", "Settings", "End run..." and "Clear plan..." in that order. Settings SHALL open the same Home page as `/ct settings` and preserve the selected plan, step, results and run status. Where the game has no menu API, a click SHALL keep its direct End run question.

#### Scenario: Menu items
- **WHEN** a run is active and the player clicks the Menu control
- **THEN** the menu shows Import, Settings, End run and Clear plan, in that order

#### Scenario: Return to an active plan
- **WHEN** the player selects Settings after recording a result
- **THEN** the settings window opens on Home
- **AND** closing it leaves the same run, current step and results in place
