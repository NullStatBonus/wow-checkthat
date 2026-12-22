## MODIFIED Requirements

### Requirement: Standalone settings window follows the shared design
The addon SHALL open one native LTT settings window with Home, Plans, Appearance, Advanced, Profiles and About. Blizzard category launchers and slash routes SHALL open the same pages. A missing provider SHALL explain how to retry without rendering an alternate window.

#### Scenario: Open a page directly
- **WHEN** the player runs `/ct settings plans`
- **THEN** the window opens on Plans with its purpose visible

#### Scenario: Open Profiles
- **WHEN** the player runs `/ct settings profiles`
- **THEN** the window opens on Profiles

### Requirement: Controls follow the shared vocabulary
The addon SHALL use LTT controls, adaptive layout, checkboxes, bounded sliders and commands. Disabled values SHALL remain intact.

#### Scenario: Appearance slider
- **WHEN** the player sets card scale
- **THEN** the card rescales immediately and the value is saved in the profile
