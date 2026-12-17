## ADDED Requirements

### Requirement: Tutorial queues and client controls preserve transitions

Level 9 SHALL reproduce the supported tutorial callbacks on Forever and console and edit controls on both clients.

#### Scenario: Lock an inventory item

- **WHEN** an item lock matches the bag and slot of the current tip
- **THEN** the tutorial restarts and continues listening for completion without duplicating its queue entry

#### Scenario: Select automatic tutorials on Forever

- **WHEN** a player qualifies for specialization help
- **THEN** the client selects the talent micro button and keeps automatic talent point and starter build tips disabled

#### Scenario: Acknowledge a profession tip

- **WHEN** the player acknowledges the first profession tip and the tutorial completes
- **THEN** subsequent attempts check the completion bit and skip the tip

#### Scenario: Filter console messages

- **WHEN** the user changes the message filter
- **THEN** the console rebuilds the display from saved history using case-insensitive matching

#### Scenario: Refresh an edit dialog

- **WHEN** the user drags a setting slider and the dialog refreshes
- **THEN** the active slider stays attached while the other controls refresh

#### Scenario: Record tutorial completion on an empty bitfield

- **WHEN** the caller sets a valid high flag on an empty closedInfoFrames value and then sets a low flag
- **THEN** both flags read back as set and adjacent unset flags remain clear
