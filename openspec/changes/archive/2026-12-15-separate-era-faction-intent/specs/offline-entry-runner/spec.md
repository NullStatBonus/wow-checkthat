## ADDED Requirements

### Requirement: Era faction selection intent
Level 9 SHALL record an eligible neutral Era player's requested faction without changing allegiance or emitting a success event on request.

#### Scenario: Request precedes confirmation
- **WHEN** the addon chooses Alliance for an eligible neutral player
- **THEN** the fixture retains ID 2 until a replacement player snapshot or reload and leaves confirmation to the supplied response
