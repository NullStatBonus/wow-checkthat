## ADDED Requirements

### Requirement: Communities and invitation lifecycle

Level 9 SHALL connect the stock community controls to club, stream and invitation state on both clients.

#### Scenario: Reopening a panel

- **WHEN** the player closes a community panel and opens it after the invitation list changes
- **THEN** the named list releases its subscriptions while hidden and refreshes from the latest state when shown

#### Scenario: Reviewing a ticket

- **WHEN** a valid ticket response arrives after a link click
- **THEN** the panel displays the pending ticket without joining the club and removes it when the club becomes subscribed

#### Scenario: Ticket lifetime

- **WHEN** a test creates a timed club ticket
- **THEN** the native duration uses seconds and the resulting creation and expiry timestamps use microseconds

#### Scenario: Club finder response timing

- **WHEN** the client finds an existing club posting
- **THEN** the caller can read the cache before the recruitment response arrives on the virtual clock

#### Scenario: Restricted languages

- **WHEN** a test configures available languages with restrictions
- **THEN** the current locale respects restrictions while the recruitment dropdown can request the full ordered list
