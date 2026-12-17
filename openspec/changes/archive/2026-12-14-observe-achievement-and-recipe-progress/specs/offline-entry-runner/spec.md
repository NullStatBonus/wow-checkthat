## ADDED Requirements

### Requirement: Locale query subsets
Level 9 SHALL support common Latin auction text on both clients and use the selected Forever locale for supported formatting.

#### Scenario: Return native string positions
- **WHEN** a Forever test requests character boundaries in supported decomposed Latin text
- **THEN** the offsets use one-based byte positions and keep the accent with its letter

#### Scenario: Format a short UTC date
- **WHEN** the French context formats the Unix epoch as a short UTC date
- **THEN** the day precedes the month and the year uses four digits
