## ADDED Requirements

### Requirement: Era finder join intent
Level 9 SHALL support an opt-in Era trace of batch and single join requests without enabling finder services or changing the live queue fixture.

#### Scenario: Addon changes its selection after submitting
- **WHEN** an addon calls JoinLFG with selected dungeons and then clears them
- **THEN** the recorded batch retains the original ordered IDs

#### Scenario: Addon requests a single known dungeon
- **WHEN** JoinSingleLFG names a configured dungeon in the category
- **THEN** the trace records only that dungeon and leaves pending choices and queue events unchanged
