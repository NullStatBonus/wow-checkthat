## ADDED Requirements

### Requirement: Comparable client inventories and shared housing and season state

The level 9 runner SHALL keep housing transitions and challenge records consistent. Inventory comparison SHALL distinguish build and type limitations.

#### Scenario: Different client builds
- **WHEN** a recorded build differs from the simulated build
- **THEN** the comparison reports zero verified calls

#### Scenario: Leaving the interior
- **WHEN** a player leaves the house during layout editing
- **THEN** room selection clears and exterior mode uses the new plot location

#### Scenario: Prior season history
- **WHEN** a completed run belongs to another season
- **THEN** it cannot replace the current weekly best
