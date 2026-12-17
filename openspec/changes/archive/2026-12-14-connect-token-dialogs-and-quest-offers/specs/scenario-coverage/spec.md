## ADDED Requirements

### Requirement: Observe shared quest requests
The event probe SHALL exercise shared quest confirmation on Era and Forever.

#### Scenario: Receive an offer
- **WHEN** a quest snapshot adds a shared offer
- **THEN** the subscribed addon receives QUEST_ACCEPT_CONFIRM with sender, title and quest ID
