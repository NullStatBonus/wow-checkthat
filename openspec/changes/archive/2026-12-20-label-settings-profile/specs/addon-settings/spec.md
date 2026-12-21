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
