## ADDED Requirements

### Requirement: Explicit friendly target recapture

Forever 71427 CTProbe SHALL capture fresh nonplayer friendly observations with forward reaction 5 and reverse reactions 4 and 5 by input alone. The original U6 save and default preview SHALL remain unchanged.

#### Scenario: A reaction repeats before completion

- **WHEN** a repeated input produces a different result
- **THEN** the probe keeps the first reading and the separate set fails import

#### Scenario: The maintainer selects the new set

- **WHEN** the maintainer requests the pair and both inputs are complete
- **THEN** the importer requires each earlier partial observation to match all its recorded fields together in the new set
- **AND** fully specified input conflicts still block verification
- **AND** no other target scene needs to be repeated

#### Scenario: Only watch results exist

- **WHEN** either fresh reading is absent
- **THEN** no diagnostic substitutes for it
