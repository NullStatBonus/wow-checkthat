## ADDED Requirements

### Requirement: Current slot queries

The level 9 simulator SHALL resolve supported action text and use counts, inventory location data and vendor item and cost queries from the current character state on each client.

#### Scenario: A vendor offers an item with multiple costs

- **WHEN** an addon reads the cost count and selects the second cost
- **THEN** the count includes both entries and the returned texture, quantity, link and currency name belong to the second entry

#### Scenario: A slot changes

- **WHEN** a populated bag or action slot is replaced or emptied
- **THEN** subsequent queries reflect the new contents without returning data from the previous slot
