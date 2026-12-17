## ADDED Requirements

### Requirement: Forever stock aura frame map keys
With the pinned Forever UI loaded, level 9 SHALL reject normal reads and writes of absent secret keys in fresh stock aura group frame maps. General table security SHALL remain defaulted.

#### Scenario: Secret key in a new aura group
- **WHEN** code looks up or assigns a previously absent secret key in the group's frame map
- **THEN** the operation raises an error and leaves the map unchanged

#### Scenario: Secret value under a public key
- **WHEN** code stores a secret value under an ordinary aura ID
- **THEN** the map returns that value and permits removal
