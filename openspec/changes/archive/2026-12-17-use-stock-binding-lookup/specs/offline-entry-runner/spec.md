## ADDED Requirements

### Requirement: Share stock input resolution
The level 9 runner SHALL retain the loaded Blizzard binding lookup and use the existing key command fallback when stock code is absent.

#### Scenario: Modified key with an override
- **WHEN** an addon queries a keyboard input with Shift and Meta held
- **THEN** the active override takes priority and clearing it restores the stored command

### Requirement: Distinguish missing and disabled settings
Level 9 SHALL keep unknown boolean settings distinct from disabled settings and use recorded unavailable expansion caps when no explicit cap exists.

#### Scenario: Missing CVar
- **WHEN** a boolean query reads an unknown setting
- **THEN** both the public and namespaced functions return one nil

#### Scenario: Unavailable expansion
- **WHEN** the addon queries expansion index 1 or 2 without a cap entry
- **THEN** the result is zero
