## ADDED Requirements

### Requirement: Attribute uncertain merchant resale prices

Level 9 SHALL report addon calls that depend on assumed resale prices as chosen defaults and preserve supplied and recorded prices, including zero.

#### Scenario: Resale relies on a fallback

- **WHEN** an addon checks sale eligibility or attempts a sale with a missing or estimated price
- **THEN** the confidence report lists the affected call and cannot award HIGH confidence

#### Scenario: Purchase without a resale check

- **WHEN** an addon only buys an item whose resale price is unknown
- **THEN** the unused resale estimate does not reduce confidence
