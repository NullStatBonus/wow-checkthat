## ADDED Requirements

### Requirement: Combat and inventory event delivery
The event probe SHALL observe addon callbacks for explicit combat hits, attributed kills, world drops, bag resizing and successful loot.

#### Scenario: Distinguish kill attribution
- **WHEN** the fixture supplies a hit followed by an attributed killing blow
- **THEN** both hits signal combat and only the killing blow signals a party kill

#### Scenario: Observe inventory transitions
- **WHEN** the probe requests deletion, resizes an open bag and successfully loots an item
- **THEN** subscribers observe the deletion request, bag closure and item push
