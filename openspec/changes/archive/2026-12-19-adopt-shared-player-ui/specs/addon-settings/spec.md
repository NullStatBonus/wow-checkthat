## ADDED Requirements

### Requirement: Keep settings reachable during a run
The addon SHALL use a single settings window with Home, Plans, Appearance, Advanced, Profiles and About in that order. Selecting a page or rejecting a change SHALL preserve active run state and evidence.

#### Scenario: Return to a run
- **WHEN** a player opens settings from the card, edits a preference and returns
- **THEN** the same question, note, recorded results and live evidence remain available

#### Scenario: Recover a page
- **WHEN** a page cannot open or refresh
- **THEN** a visible reason, Retry and navigation remain available without writing settings or starting another window

#### Scenario: Change profile
- **WHEN** a player selects a different profile through the shared Profiles page
- **THEN** the scope and appearance update without changing plans, logging, runs or captured evidence

## MODIFIED Requirements

### Requirement: Standalone settings window follows the shared design
The addon SHALL open a single resizable CheckThat window with Home, Plans, Appearance, Advanced, Profiles and About. These pages SHALL be reachable directly and from the game’s Settings window. The sidebar SHALL switch to a page selector when space is limited. If the shared library is unavailable, the existing Ace settings window MAY open supported pages other than Profiles.

#### Scenario: Open a page directly
- **WHEN** the player runs `/ct settings plans`
- **THEN** the window opens on Plans with its purpose visible

#### Scenario: Open Profiles
- **WHEN** the player runs `/ct settings profiles`
- **THEN** the window opens on Profiles

### Requirement: Settings scope is shared by default
Settings SHALL use the shared Default profile until the player chooses another profile on the Profiles page. Run data (plans, runs, log) SHALL be account-wide and SHALL NOT change with the profile.

#### Scenario: Switch scope
- **WHEN** the player confirms a switch on the Profiles page
- **THEN** that profile is used, nothing is copied, and the profile left keeps its values

#### Scenario: New character
- **WHEN** a character loads CheckThat for the first time
- **THEN** it uses the Default profile

### Requirement: Profiles page
The addon SHALL mount the unmodified LibThatThat NewProfilesPage descriptor for every Profiles entry point. The page SHALL show the active profile and the six shared controls. LibThatThat SHALL own the single confirmation for switch, reset, copy and delete. CheckThat SHALL recheck the active profile and eligibility and perform one approved AceDB operation. Opening the page SHALL leave saved data unchanged.

#### Scenario: Choose another profile
- **WHEN** a player confirms Switch profile or an Existing Profiles selection
- **THEN** the selected profile applies once without copying settings and the page shows the new name

#### Scenario: Create a profile
- **WHEN** the player submits a valid unique name with Okay or Enter
- **THEN** the addon creates and selects a profile with default settings without a second prompt

#### Scenario: Protect assigned profiles
- **WHEN** another character uses a profile or the key identifies a character, the shared Default profile or the current profile
- **THEN** the addon excludes it from Delete a Profile and rejects a stale delete request for it

#### Scenario: Discard a pending decision
- **WHEN** the player cancels, closes or leaves the page, or the active profile, owner or eligibility changes
- **THEN** the old confirmation cannot change any profile

#### Scenario: Missing profile support
- **WHEN** the active library lacks NewProfilesPage or is older than minor 16
- **THEN** asking for Profiles reports that it is unavailable without opening an Ace page, and other supported pages remain usable
