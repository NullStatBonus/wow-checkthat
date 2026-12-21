## MODIFIED Requirements

### Requirement: Standalone settings window follows the shared design
The addon SHALL open one native LTT settings window with Home, Plans, Appearance, Advanced, Profiles and About. Blizzard category launchers and slash routes SHALL open the same pages. A missing provider SHALL explain how to retry without rendering an alternate window. Each page SHALL label the active profile under the addon name as `Profile: <name>` in the player's language. The name SHALL display literally and follow the active profile.

#### Scenario: Open a page directly
- **WHEN** the player runs `/ct settings plans`
- **THEN** the window opens on Plans with its purpose visible

#### Scenario: Open Profiles
- **WHEN** the player runs `/ct settings profiles`
- **THEN** the window opens on Profiles

#### Scenario: Identify the active profile
- **WHEN** the player opens settings on Default and then switches to a profile named Test
- **THEN** the heading changes from `Profile: Default` to `Profile: Test` and stays current on other pages

#### Scenario: Unavailable profile name
- **WHEN** the active profile name cannot be read
- **THEN** the header shows `Profile: Unavailable`

## ADDED Requirements

### Requirement: Start and inspect the intended run

CheckThat SHALL use one pending plan for Home, the checklist and the category picker. A visual start action SHALL ask before replacing an unfinished run and recheck the selection on acceptance. The explicit slash start command keeps its contract.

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
