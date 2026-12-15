## ADDED Requirements

### Requirement: Timer frame calibration
Verification SHALL compare the relative frame counts for both nested timer paths with independently attributed client readings. The level 9 probe SHALL reproduce one tick on both supported clients.

#### Scenario: Timer scheduled during update
- **WHEN** the one-shot update handler schedules a zero-delay timer
- **THEN** the probe observes one tick of its earlier counter before that timer runs

#### Scenario: Widget observations survive a reload
- **WHEN** a saved widget reading matches but the timer session is missing or has a different build
- **THEN** the verifier withholds live credit and identifies the timer evidence gap
