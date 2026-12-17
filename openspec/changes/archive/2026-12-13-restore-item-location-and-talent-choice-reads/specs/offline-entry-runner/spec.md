## ADDED Requirements

### Requirement: Location and talent choice consistency

Level 9 SHALL preserve current item lookups and stock talent choice art across simulator updates.

#### Scenario: A bag slot changes contents
- **WHEN** items move through an empty slot and exchange locations
- **THEN** each location reports the new occupant's binding and scrapping eligibility and each GUID follows its item

#### Scenario: A large circular talent choice opens
- **WHEN** the selection frame creates choices without the stock art table
- **THEN** each choice can resolve its large circle border and spend font during the first visual update
