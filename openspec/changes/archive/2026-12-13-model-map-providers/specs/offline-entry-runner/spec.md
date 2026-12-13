## ADDED Requirements

### Requirement: Map providers preserve client-specific marker behavior

Level 9 SHALL model the supported regional, group, quest and vignette map callbacks for each client and accept optional Forever fog and POI classification data.

#### Scenario: Remove a duplicate marker

- **WHEN** one of two unique vignettes with the same ID disappears
- **THEN** the provider retains the surviving GUID and matching pin at the same index

#### Scenario: Hide the vignette provider

- **WHEN** a visible provider is hidden
- **THEN** it unregisters the update event and cancels its ticker

#### Scenario: Refresh map fog

- **WHEN** the Forever fog update event arrives with new settings for the same fog ID
- **THEN** the frame reapplies the new mask scalar

#### Scenario: Select points of interest

- **WHEN** a Forever map contains a point marked as both an event and a race
- **THEN** both filtered lists include that point in map order

#### Scenario: Remove an Era quest provider

- **WHEN** the base handler clears the owning map before quest callback removal
- **THEN** the handler reports the failed lookup and the callbacks remain registered
