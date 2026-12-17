## ADDED Requirements

### Requirement: Per-request quest loading delay
The Forever level 9 simulator SHALL accept optional nonnegative integer frame delays keyed by quest ID in `quests.loadFrames`. Pending requests SHALL retain their original delays. The default SHALL remain asynchronous with zero intervening frames.

#### Scenario: Another request completes first
- **WHEN** an addon requests a delayed quest followed by a quest with no configured delay
- **THEN** the second response arrives first and the first response arrives after its configured frame count
