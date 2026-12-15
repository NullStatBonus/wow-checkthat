## ADDED Requirements

### Requirement: Separate incoming arena invitations from action results
The coverage report SHALL classify an Era arena team invitation supplied only by an incoming fixture as inbound.

#### Scenario: A team invites a player
- **WHEN** the event probe supplies an invitation in a team season
- **THEN** the addon observes the inviter and team fields without joining a team
