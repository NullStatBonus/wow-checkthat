## ADDED Requirements

### Requirement: Direct calls to verified client extension hooks
Level 9 SHALL keep verified inherited hooks separate from substantive methods and report direct empty calls as defaults.

#### Scenario: Inherited empty hook
- **WHEN** the configured child shares an empty parent function and the matching packaged parent is explicitly marked as a hook
- **THEN** the child hook is eligible for the separate hook list and direct calls count as defaults

#### Scenario: Addon override
- **WHEN** an addon replaces an empty hook with its own method
- **THEN** the override runs without recording an empty client call

#### Scenario: Last chat window cleared
- **WHEN** the chat utility clears the last active window
- **THEN** the alias returns nil and its modeled accessors distinguish it from a missing frame
