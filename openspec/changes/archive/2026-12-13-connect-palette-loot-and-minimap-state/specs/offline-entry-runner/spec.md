## ADDED Requirements

### Requirement: Native palette data and interaction state

The level 9 harness SHALL supply independent captured color records during UI startup and use fixture state for minimap event requests, item overlays and loot interactions.

#### Scenario: Build client colors

- **WHEN** the census pairs a color object with matching text markup
- **THEN** the palette exposes its tag and RGBA values without sharing mutable records across reads

#### Scenario: Request an external event

- **WHEN** a test requests an available event URL
- **THEN** the harness records the request without launching anything
- **AND** Forever reports a result only when explicitly supplied

#### Scenario: Loot the open window

- **WHEN** Forever requests Loot All
- **THEN** each slot follows the same restrictions as a single loot attempt
- **AND** processing stops if the window closes or is replaced

#### Scenario: Check a carried item

- **WHEN** a Forever addon queries an item overlay or spell condition
- **THEN** identifier queries use item metadata and location queries use the live bag slot
