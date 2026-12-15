## ADDED Requirements

### Requirement: Record Era auction bid intent
Level 9 SHALL record the requested visible Era auction row and positive integer copper amount for an open list or bidder view without changing money or auction results.

#### Scenario: Filtered browse view
- **WHEN** an addon bids on the first visible row of a filtered page
- **THEN** the request identifies that row and its supplied item ID

#### Scenario: Auction house closes
- **WHEN** an addon closes the auction house after a bid attempt
- **THEN** the recorded request clears and subsequent bids while closed leave it absent
