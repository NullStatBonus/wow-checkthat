## ADDED Requirements

### Requirement: Shared controls reflect current client and owner state

Level 9 SHALL update unit indicators, menu owners, talent displays and group search controls from the supplied state on Era and Forever.

#### Scenario: Change the health warning

- **WHEN** a living player reaches 35 percent health with warnings enabled and no blocking overlay
- **THEN** the low health pulse starts and stops on recovery outside fullscreen combat

#### Scenario: Refresh a stance and a pet

- **WHEN** a stance becomes active and the pet attacks
- **THEN** the selected stance reflects the active form and the attack texture uses the client tint

#### Scenario: Reinitialize a menu

- **WHEN** a menu proxy requests a refresh
- **THEN** the owner and description refer to the same menu through response and close

#### Scenario: Filter group results

- **WHEN** a group search selection changes
- **THEN** the browse controls use the selected filters and current results

#### Scenario: Update a talent display

- **WHEN** an addon changes the active talent subtree or requests a purchase
- **THEN** the display uses the current tree and the configured confirmation path
