## ADDED Requirements

### Requirement: Service state refreshes
The level 9 harness SHALL distinguish chat server transitions from Battle.net, preserve existing membership on a failed block and expose updated club, guild and voice state before callbacks.

#### Scenario: Block capacity
- **WHEN** a new Battle.net block is requested with a configured RID or CID capacity failure
- **THEN** the listener receives that failure type and the list stays unchanged

#### Scenario: Guild reward catalog
- **WHEN** the guild reward rows change without a request
- **THEN** listeners receive the catalog update and can read the new rows without a request reply

#### Scenario: Stable identities
- **WHEN** a club member changes presence or a voice member changes activity in the same parent
- **THEN** the update identifies that member and parent without inserting a new member
