## ADDED Requirements

### Requirement: Stock listing comment reference
Level 9 SHALL connect the stock premade listing comment box to user edits, creation field clearing and active entry copying on both clients.

#### Scenario: Update and restore a listing
- **WHEN** a player edits the comment, updates the listing, clears creation fields and copies the active entry
- **THEN** the registered box shows the updated comment and unrelated boxes stay unchanged

### Requirement: Mouselook override request
Level 9 SHALL expose the last mouselook override request without dispatching input.

#### Scenario: Optional command
- **WHEN** the caller supplies only a valid key
- **THEN** the request retains the normalized key and the normal binding remains unchanged
