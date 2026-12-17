## ADDED Requirements

### Requirement: Level 9 nameplate and aura updates

The level 9 runner SHALL keep nameplate frames, cast bars and displayed aura state consistent with fixture changes on both client tracks.

#### Scenario: A token changes occupants

- **WHEN** a slot receives a different GUID
- **THEN** release the old occupant before attaching the replacement and reuse the slot frame without another creation event

#### Scenario: An active plate changes size

- **WHEN** the style or size CVar changes
- **THEN** apply the new options to the active cast bar in packaged and configured modes

#### Scenario: A preview closes

- **WHEN** a settings preview with sample auras closes
- **THEN** unregister the script plate and release its unit frame

#### Scenario: A unit aura changes

- **WHEN** the displayed unit receives an aura update
- **THEN** refresh eligible buff or plate entries according to their filters and display limits
