## ADDED Requirements

### Requirement: Shared client controls and delayed item state

The level 9 runner SHALL preserve client-specific panel state, item iteration order, grouped load callbacks and local UI actions for supported fixtures.

#### Scenario: Requested visibility changes while locked

- **WHEN** an Era frame receives a visibility request while locks override it
- **THEN** the highest priority active rule controls visibility until release restores the latest requested state

#### Scenario: Grouped loads are cancelled

- **WHEN** a pending item group is cancelled before the records become available
- **THEN** later record delivery does not invoke its completion callback

#### Scenario: Muted sound toggle

- **WHEN** an addon toggles effects while all sound is disabled
- **THEN** the disabled status appears and individual sound preferences are unchanged

#### Scenario: Item context matches a bag slot

- **WHEN** an inventory helper finds a matching bag slot and its callback requests a stop
- **THEN** the helper skips equipment and all subsequent bag slots

### Requirement: Consistent empty hook accounting

The coverage probe SHALL check every modeled provider for empty Lua function bodies before crediting methods.

#### Scenario: Empty gossip hover hook

- **WHEN** an installed gossip hover method is an empty extension point
- **THEN** it counts as a default in the method inventory even if the rest of the button has working behavior
