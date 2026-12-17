## ADDED Requirements

### Requirement: Catalog panels and permanent letter copies
Level 9 SHALL connect available stock shop scripts to their local controls and support copying eligible mail to a readable bag item.

#### Scenario: Shop preview visibility
- **WHEN** the addon opens and closes a store preview
- **THEN** the stock store callbacks record the visibility transitions

#### Scenario: Local catalog selections
- **WHEN** the source-backed catalog receives a top-up or refund request
- **THEN** the panel reflects the request and handles escape without a transaction

#### Scenario: Retry a letter copy
- **WHEN** the bag is full and the player retries after freeing a slot
- **THEN** only the successful claim marks the message copied and creates one readable letter
