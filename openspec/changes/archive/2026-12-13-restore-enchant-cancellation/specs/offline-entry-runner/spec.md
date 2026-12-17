## ADDED Requirements

### Requirement: Temporary enchant cancellation
Level 9 SHALL cancel only the selected temporary enchantment and preserve other slots and unrelated types.

#### Scenario: Era legacy index
- **WHEN** a scenario cancels index two
- **THEN** the off-hand enchantment clears independently of main hand and ranged slots

#### Scenario: Forever stock fallback
- **WHEN** the matching compatibility source is enabled and the same item carries an imbue and a temporary enchantment
- **THEN** the legacy wrapper removes the preferred imbue and the getter reports the remaining temporary enchantment

#### Scenario: Forever explicit cancellation
- **WHEN** a scenario requests a specific temporary enchantment type through C_Spell
- **THEN** the matching weapon loses only that type
