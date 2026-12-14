## ADDED Requirements

### Requirement: Guarded panel loading and social responses

Level 9 SHALL respect stock panel load results and keep local responses consistent with current social state.

#### Scenario: Unavailable panels
- **WHEN** Forever inspection, barber or player choice loading fails
- **THEN** the corresponding stock entry point does not display its panel

#### Scenario: In-game narration
- **WHEN** the stock narration manager initializes in the addon environment
- **THEN** screen narration remains inactive

#### Scenario: Guild invitation
- **WHEN** an eligible player accepts a pending invitation
- **THEN** membership reflects the invited guild and the invitation is consumed

#### Scenario: Trade partner
- **WHEN** an eligible nearby partner accepts the simulated trade
- **THEN** the NPC unit identifies the partner while the offer is open

#### Scenario: Vote already cast
- **WHEN** the player repeats a vote on the same active removal proposal
- **THEN** the vote counters remain unchanged
