## ADDED Requirements

### Requirement: Exercise probe and panel checks with representative level 9 data
Level 9 probe dry runs SHALL use the same census data as the entry runner. Forever restriction checks SHALL verify panel requests with both packaged and pinned providers.

#### Scenario: Closed timeline dry run
- **WHEN** the Forever probe reads the timeline with Edit Mode closed
- **THEN** the test verifies addition and cancellation within one call

#### Scenario: Restricted Forever account
- **WHEN** the auction and crafting handlers run while restricted
- **THEN** the test verifies both error messages and auction closure with no panel requests
