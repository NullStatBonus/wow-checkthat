## ADDED Requirements

### Requirement: Shared list and channel controls preserve offline selection and cleanup

The level 9 fake client SHALL support shared search, scrolling, unit position and channel control transitions on Classic Era and Forever.

#### Scenario: Search and autocomplete

- **WHEN** an edit box cycles past visible results or accepts an autocomplete suffix
- **THEN** selection wraps or the cursor remains at the end of the typed prefix respectively

#### Scenario: Scroll updates

- **WHEN** a scroll box queues multiple updates before the next tick
- **THEN** it coalesces updates and restores the size handler

#### Scenario: Unit position queries

- **WHEN** a frame requests inactivity status again before the configured delay expires
- **THEN** the cached result supplies the color decision

#### Scenario: Channel panel refresh

- **WHEN** the list refreshes with the selected channel still present and the panel then closes
- **THEN** selection survives refresh and the panel releases stream focus on hide
