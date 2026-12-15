## ADDED Requirements

### Requirement: Pet collection observation after initialization
Coverage SHALL observe new pet additions through journal changes on both clients.

#### Scenario: Collect a known species
- **WHEN** the initialized journal gains a collected GUID
- **THEN** the callback receives the GUID and can resolve its species through the updated journal
- **AND** repeating the same snapshot sends no additional callback
