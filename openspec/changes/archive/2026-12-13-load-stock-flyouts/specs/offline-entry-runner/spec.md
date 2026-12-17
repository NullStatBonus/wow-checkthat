## ADDED Requirements

### Requirement: Stock popup inheritance for radial flyouts

The level 9 source loader SHALL load Blizzard_Flyout before gamepad action bars when both are available.

#### Scenario: A Forever radial popup changes direction

- **WHEN** the owner of a radial or spell flyout changes direction from right to up
- **THEN** the popup reports vertical orientation and retains the owner and cross-axis size
- **AND** setting the border color updates all four regions
- **AND** closing the popup delegates to its owner
