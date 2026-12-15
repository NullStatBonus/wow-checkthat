## ADDED Requirements

### Requirement: Poll the active run independently of card focus
While the game UI is visible, pending background checks SHALL continue on the active character's open run even when foreground checks pause.

#### Scenario: Review an ended run
- **WHEN** a background check passes while the card displays an ended run
- **THEN** the open run receives the result and the displayed run keeps its revision and focus

#### Scenario: Wait on the Start screen or a held result
- **WHEN** a fact would satisfy both a pending background check and the paused foreground step
- **THEN** only the background check completes
