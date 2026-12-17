## ADDED Requirements

### Requirement: Scroll state follows the active view

The level 9 runner SHALL propagate scroll and selection state between paired controls, detach replaced providers and compute linear view ranges from the current row extents.

#### Scenario: Replace a provider

- **WHEN** a list view replaces a provider and the old provider receives another row
- **THEN** the old provider no longer invalidates the view

#### Scenario: Register controls twice

- **WHEN** an addon registers a paired scroll box and bar again and changes the position
- **THEN** the other control receives one update

#### Scenario: View begins in a gap

- **WHEN** a virtualized linear view starts inside the spacing after a row
- **THEN** the visible range starts with the next row

#### Scenario: Recycle a row

- **WHEN** a Forever list view releases a row with its own narration callback
- **THEN** the original callback remains on the row
