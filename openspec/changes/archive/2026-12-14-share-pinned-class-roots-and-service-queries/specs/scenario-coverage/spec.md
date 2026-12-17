## ADDED Requirements

### Requirement: Class root hook provenance
Coverage SHALL identify empty Object callbacks only when the installed stock function agrees with the reviewed source declaration and empty bytecode.

#### Scenario: A class constructor has behavior
- **WHEN** the stock class library provides an empty subclass hook and a working constructor
- **THEN** only the empty callback receives hook attribution
