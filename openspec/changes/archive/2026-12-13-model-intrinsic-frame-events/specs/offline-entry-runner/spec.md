## ADDED Requirements

### Requirement: Intrinsic frame callbacks and map movement

The level 9 runner SHALL support event controls in XML and Lua and keep their intrinsic callback ordering when addon code replaces a handler. The map scroll controller SHALL use the configured viewport and map layers.

#### Scenario: Replace a scroll script

- **WHEN** an addon replaces the vertical scroll handler and changes the offset
- **THEN** subscribers receive the new offset before the replacement script runs

#### Scenario: Resize an event frame

- **WHEN** an addon changes a frame size and repeats the same size
- **THEN** the size callback runs once after the addon handler

#### Scenario: Create an event edit box

- **WHEN** an XML event edit box gains focus
- **THEN** the callback identifies the edit box and its native edit methods remain available

#### Scenario: Initialize map scrolling

- **WHEN** the stock map scroll container loads
- **THEN** it refers to the world map and keeps its measured canvas scale
