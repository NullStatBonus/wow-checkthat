## ADDED Requirements
### Requirement: Channel callback attribution
The listener SHALL distinguish incoming chat and logged addon delivery from local channel list queries.

#### Scenario: Query channel members
- **WHEN** the fixture requests a list for a channel with member data
- **THEN** the listener attributes the list callback to the query and excludes it from inbound-only delivery
