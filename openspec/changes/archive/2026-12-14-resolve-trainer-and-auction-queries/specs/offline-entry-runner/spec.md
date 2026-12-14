## ADDED Requirements

### Requirement: Trainer and auction fixture queries
Level 9 SHALL resolve trainer links and rank values on both clients and Era auction subclasses and deposits from fixture records.

#### Scenario: Read trainer data
- **WHEN** a visible service has an item link and the trainer has rank values
- **THEN** the service query returns that link and the rank query returns rank, maximum and modifier in order

#### Scenario: Quote a stack on Era
- **WHEN** the seller requests multiple stacks for a priced duration and queries the item class
- **THEN** the quote uses the total requested quantity and the subclass query returns separate ordered IDs
