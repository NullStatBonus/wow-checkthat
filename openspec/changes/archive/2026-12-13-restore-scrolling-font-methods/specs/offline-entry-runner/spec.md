## ADDED Requirements

### Requirement: Late stock mixin methods
Level 9 SHALL use nonempty methods from late Blizzard mixins over unmodeled default methods and preserve existing measured and behavioral providers.

#### Scenario: Scroll text changes after scrolling
- **WHEN** an addon changes the text in a source-backed scrolling font template
- **THEN** the XML font container resizes to the text and the scroll position returns to the start

#### Scenario: Settings and health bar initialization
- **WHEN** stock settings lists or Forever tooltip unit health bars load
- **THEN** the list receives its linear view and the health bar uses the range from zero to one

### Requirement: Stock scroll child identity
Level 9 SHALL instantiate the captured ScrollChild hierarchy before template initialization.

#### Scenario: Input scroll frame startup
- **WHEN** the input scroll frame template loads
- **THEN** the edit box is the scroll child and owns its instructions font string

#### Scenario: UI bootstrap failure
- **WHEN** the client records a template startup error during UI source setup
- **THEN** setup fails before generating inventories
