## ADDED Requirements
### Requirement: Character service transitions
Level 9 SHALL preserve identities across inspections, group changes and pet updates and distinguish instance travel from login.

#### Scenario: A target changes before inspection completes
- **WHEN** the pending unit resolves to another GUID on the next tick
- **THEN** no readiness event fires for the stale request

#### Scenario: Travel within a session
- **WHEN** a loading instance is replaced by the destination
- **THEN** the addon observes world entry with both login and reload flags false

#### Scenario: Repeated pet snapshot
- **WHEN** a pet with the same GUID keeps the same happiness and experience
- **THEN** the harness emits no new happiness or experience update

### Requirement: Guild actions and Era frame queries
The harness SHALL use the active guild roster and Era unit fixtures to answer guild and unit frame calls.

#### Scenario: Confirm guild master replacement
- **WHEN** an eligible officer confirms the popup with a ranked guild roster
- **THEN** the player becomes guild master and a second request has no effect

#### Scenario: Override exact health knowledge
- **WHEN** an Era unit has an explicit health knowledge flag
- **THEN** the predicate returns the supplied flag
