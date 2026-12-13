## ADDED Requirements

### Requirement: Level 9 control state survives callback dispatch

The runner SHALL model settings, menu, slider, layout and scroll state for both clients and interface transition callbacks for Forever.

#### Scenario: List provider is emptied and refilled

- **WHEN** a registered table builder sees a populated list whose provider is flushed and repopulated
- **THEN** released rows are removed before the next sort and the builder receives the new row

#### Scenario: Slider interactions overlap

- **WHEN** hover and click flags overlap on a slider
- **THEN** the first flag starts interaction and the last clear ends it

#### Scenario: Settings and menu ownership

- **WHEN** a setting changes or a menu responder selects an entry
- **THEN** callbacks observe the current setting or menu owner through the shared registry

#### Scenario: Anchor removal

- **WHEN** a control clears one named point
- **THEN** other anchors retain their relative points and offsets

#### Scenario: Forever input transitions

- **WHEN** a subscriber returns to an interface style with a registered setup function
- **THEN** setup runs once for that style and priority callbacks run before normal callbacks
