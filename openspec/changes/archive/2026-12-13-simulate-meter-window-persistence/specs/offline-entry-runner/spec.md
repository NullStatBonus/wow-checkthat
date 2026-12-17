## ADDED Requirements

### Requirement: Panel lifetime and control state

The offline runner SHALL support active panel subscriptions after source initialization and preserve client-specific control behavior.

#### Scenario: Meter window reuse

- **WHEN** a Forever meter window reopens
- **THEN** the window receives updates once and retains saved preferences without restoring a stale encounter ID

#### Scenario: Runtime subscriptions

- **WHEN** a panel creates a frame or registers a callback after the loader finishes
- **THEN** its subscriptions receive events while startup placeholders stay isolated

#### Scenario: Control changes

- **WHEN** a fixture changes a quick keybinding, roster selection, spell button or transform control
- **THEN** the current button and menu state reflect that input on supported clients
