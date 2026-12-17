## ADDED Requirements

### Requirement: Social frame and listing state follows the selected unit or club

The level 9 harness SHALL support stock party, community, listing and voice activity state transitions on Classic Era and Forever.

#### Scenario: In-game party template

- **WHEN** an in-game template and a character selection template share a name
- **THEN** extraction prefers the in-game definition and party slots use the corresponding unit frame mixin

#### Scenario: Community menu action

- **WHEN** the player selects a member role or opens a removal confirmation
- **THEN** the handler passes the selected club and member identifiers to the corresponding service or dialog

#### Scenario: Voice activity resumes

- **WHEN** a member resumes speech during the release delay
- **THEN** the notification updates the existing speaker row

#### Scenario: Listing role changes

- **WHEN** a listing changes the selected roles successfully
- **THEN** the role update event exposes the new values and returned tables cannot change stored choices
