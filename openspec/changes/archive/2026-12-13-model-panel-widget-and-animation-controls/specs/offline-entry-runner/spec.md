## ADDED Requirements

### Requirement: Timed animation, panel and widget controls preserve state

The level 9 harness SHALL model timed animation transitions and shared panel, voice and widget controls for Classic Era and Forever.

#### Scenario: Synchronized playback

- **WHEN** a synced group replays with the same key after one or more cycles
- **THEN** playback starts at the elapsed offset within the current cycle and clearing the key resets the offset

#### Scenario: Animation interruption

- **WHEN** a scripted translation finishes early or a health loss overlay receives a full heal
- **THEN** the translation releases its lock or the overlay clears its pending animation respectively

#### Scenario: Widget set replacement

- **WHEN** a container switches widget sets
- **THEN** it releases obsolete widgets and updates registration for the new set

#### Scenario: Panel and voice state

- **WHEN** a panel changes its portrait or a headset receives a pending connection event
- **THEN** the corresponding portrait layers or pending controls reflect the change
