## ADDED Requirements

### Requirement: Current player records

The level 9 client SHALL resolve supported player profile, achievement, title, merchant, mount, rune and attribute queries from current fixture data.

#### Scenario: Independent raid profiles

- **WHEN** an addon changes an option or saves a position for a named profile
- **THEN** the other profiles retain their own options and positions

#### Scenario: Category counts and tracking

- **WHEN** a character has achievements in multiple categories
- **THEN** each category counts only its entries and tracking a record twice keeps a single watch
