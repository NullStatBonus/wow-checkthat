## ADDED Requirements

### Requirement: Observe Era auction selection
The event probe SHALL exercise the existing cursor path into the Era auction sell slot.

#### Scenario: Select cloth
- **WHEN** the probe picks up cloth and selects it for sale
- **THEN** the subscribed addon receives NEW_AUCTION_UPDATE
