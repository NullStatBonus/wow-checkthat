## ADDED Requirements

### Requirement: Consistent settings and window actions
CheckThat SHALL use the shared Close button for addon windows, explain Settings sections, and present Enable debug recording, Show debug report and Clear recording in order. Home SHALL show past runs. Plans SHALL hold plan selection and start actions. Command rows SHALL distinguish commands and their Run action.

#### Scenario: Review the controls
- **WHEN** a player opens Advanced and inspects Debug
- **THEN** the recording toggle precedes report and clear actions
- **AND** closing Settings leaves the selected profile intact

## MODIFIED Requirements

### Requirement: Start and inspect the intended run

CheckThat SHALL use one pending plan for Plans, the checklist and the category picker. A visual start action SHALL ask before replacing an unfinished run and recheck the selection on acceptance. The explicit slash start command keeps its contract.

#### Scenario: Change the plan while a run is active
- **WHEN** a successful import replaces the selected plan
- **THEN** both surfaces name the new plan and start category paging at the beginning
- **AND** a failed import or canceled replacement leaves the previous work intact

#### Scenario: View past results
- **WHEN** the player opens an ended run while a different run is active
- **THEN** results and export identify the viewed run and Return to active run preserves progress

#### Scenario: Inspect settings
- **WHEN** the player opens Home or About
- **THEN** actions and menu triggers fit their content and only real destinations are interactive
