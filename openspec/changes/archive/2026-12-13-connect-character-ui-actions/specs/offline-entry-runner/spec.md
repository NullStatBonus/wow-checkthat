## ADDED Requirements

### Requirement: Level 9 character UI actions

The level 9 runner SHALL maintain repair mode on an open repair vendor, deliver enabled unseen tutorial requests, and apply release and revival restrictions to seeded deaths.

#### Scenario: Release suppression expires

- **WHEN** the suppression duration elapses before the release timer
- **THEN** the timer continues and the expired effect no longer blocks release

#### Scenario: Closed merchant

- **WHEN** the player closes a repair vendor
- **THEN** the old repair mode is inactive

#### Scenario: Tutorial already flagged

- **WHEN** a flagged tutorial is requested again before reset
- **THEN** no duplicate tutorial event fires

### Requirement: Forever Escape registration

With pinned source enabled on Forever, the runner SHALL use Blizzard's Escape handler registry.

#### Scenario: First handler claims Escape

- **WHEN** a higher priority handler returns true
- **THEN** later handlers do not run
