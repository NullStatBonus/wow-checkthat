## ADDED Requirements

### Requirement: Exercise modeled services outside addon usage
The event probe SHALL exercise existing service providers and distinguish actions from supplied notices without assigning extra addon usage weight.

#### Scenario: Commerce
- **WHEN** a fixture accepts an attachment warning and sends mail
- **THEN** the listener observes the lock, attachment update, unlock and successful send on both clients

#### Scenario: Auction outcomes
- **WHEN** the Forever fixture bids, buys, cancels and posts with a confirmation
- **THEN** the listener distinguishes the outcomes from a rejected post

#### Scenario: Social and character services
- **WHEN** the fixture uses community, voice, quest session, aura and pet operations
- **THEN** the report attributes their callbacks to the actions and checks the catalog payloads

#### Scenario: Supplied notifications
- **WHEN** the fixture supplies loot availability or a war game invitation
- **THEN** receipt alone adds no independent service credit
