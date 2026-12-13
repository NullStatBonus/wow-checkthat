## ADDED Requirements

### Requirement: Source-backed action bar and binding settings
The level 9 loader SHALL use the stock action bar settings overrides and character binding confirmation when their complete source sections are available.

#### Scenario: Action bar writes precede the server mirror
- **WHEN** two bars change ten seconds apart before the simulated server responds
- **THEN** both changes survive settlement and a write more than ten seconds later uses the latest server state

#### Scenario: Character bindings are active
- **WHEN** a test registers the binding proxy and opens the confirmation
- **THEN** Cancel preserves the character set and Accept selects the account set

#### Scenario: A settings boundary is absent
- **WHEN** either file lacks the expected end of its definition section
- **THEN** that file is skipped without running registration or startup code
