## ADDED Requirements

### Requirement: Keep support decisions separate from provider evidence

The pinned UI report SHALL classify unresolved client behaviors by reviewed client, build and exact name. It SHALL keep the underlying inventory, trace targets and confidence evidence unchanged.

#### Scenario: Excluded operational effect
- **WHEN** a reviewed operator action appears in the matching inventory
- **THEN** the scope report shows it as excluded, with no supported behavior credit and no exclusion of sibling reads

#### Scenario: Unreviewed change
- **WHEN** a new name or build appears, or a reviewed gap disappears
- **THEN** the report identifies the change for review without transferring a decision or declaring a verified fix

#### Scenario: Independent coverage commands
- **WHEN** a maintainer runs ordinary coverage without an event sample
- **THEN** the command still prints its standard summary
