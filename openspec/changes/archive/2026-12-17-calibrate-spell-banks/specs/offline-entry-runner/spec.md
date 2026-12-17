## ADDED Requirements

### Requirement: Spell membership and aura classification
Level 9 SHALL keep player and pet membership separate and honor explicit spell aura secrecy levels before client defaults.

#### Scenario: Pet membership with overrides
- **WHEN** an addon checks a pet spell with overrides enabled
- **THEN** only the pet spellbook supplies membership for the base and replacement IDs

#### Scenario: Idle spell aura classification
- **WHEN** no secrecy fixture applies
- **THEN** the aura classification defaults to NeverSecret on Era and ContextuallySecret on Forever without enabling restrictions
