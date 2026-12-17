## ADDED Requirements

### Requirement: Tutorial cues from Forever UI source

The level 9 runner SHALL load the Forever tutorial pointer and effects scripts when present and wire their captured frames.

#### Scenario: A pointer slot is reused

- **WHEN** a pointer is hidden before its delayed arrow starts and its frame is reused for a different direction
- **THEN** only the new direction starts a second arrow after half a second

#### Scenario: A quest glow and drag cue are active

- **WHEN** a quest button is highlighted twice and the drag destination moves
- **THEN** the button retains one active glow and the drag translation follows the new scaled destination

### Requirement: Translation offsets

Level 9 translation animations SHALL retain both offset coordinates independently.

#### Scenario: Replay after updating one translation

- **WHEN** one of two translations receives new offsets before replay
- **THEN** each translation reports its own latest coordinates
