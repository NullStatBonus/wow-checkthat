# addon-settings Specification

## Purpose
The standalone settings window, its pages, controls and profile scope, shared with the sibling addons.

## Requirements

### Requirement: Standalone settings window follows the shared design
The addon SHALL open one native LTT settings window with Home, Plans, Appearance, Advanced, Profiles and About. Blizzard category launchers and slash routes SHALL open the same pages. A missing provider SHALL explain how to retry without rendering an alternate window. Each page SHALL label the active profile under the addon name as `Profile: <name>` in the player's language. The name SHALL display literally and follow the active profile.

#### Scenario: Open a page directly
- **WHEN** the player runs `/ct settings plans`
- **THEN** the window opens on Plans with its purpose visible

#### Scenario: Open Profiles
- **WHEN** the player runs `/ct settings profiles`
- **THEN** the window opens on Profiles

#### Scenario: Identify the active profile
- **WHEN** the player opens settings on Default and then switches to a profile named Test
- **THEN** the heading changes from `Profile: Default` to `Profile: Test` and stays current on other pages

#### Scenario: Unavailable profile name
- **WHEN** the active profile name cannot be read
- **THEN** the header shows `Profile: Unavailable`

### Requirement: Controls follow the shared vocabulary
The addon SHALL use LTT controls, adaptive layout, checkboxes, bounded sliders and commands. Disabled values SHALL remain intact.

#### Scenario: Appearance slider
- **WHEN** the player sets card scale
- **THEN** the card rescales immediately and the value is saved in the profile

### Requirement: Settings scope is shared by default
Settings SHALL use the shared Default profile until the player chooses another profile on the Profiles page. Run data (plans, runs, log) SHALL be account-wide and SHALL NOT change with the profile.

#### Scenario: Switch scope
- **WHEN** the player confirms a switch on the Profiles page
- **THEN** that profile is used, nothing is copied, and the profile left keeps its values

#### Scenario: New character
- **WHEN** a character loads CheckThat for the first time
- **THEN** it uses the Default profile

### Requirement: Appearance options
Appearance SHALL have the tabs Theme, Card and Sound. Theme SHALL set one theme for every CheckThat window. Card SHALL offer card scale (50 to 200), background opacity (0 to 100), text opacity (0 to 100), lock position, reset position and a default look. New and reset profiles SHALL start with the Classic theme at 100% opacity. A profile saved before the themes SHALL keep a pure black background and the opacity it had. Persistent visuals SHALL draw nothing at zero opacity and keep text dimmable.

#### Scenario: Update from a version without themes
- **WHEN** a player with saved settings from 1.8.1 loads a version with themes
- **THEN** each saved profile keeps the black card at its opacity, and plans, runs and the open step stay

#### Scenario: New profile
- **WHEN** the player creates or resets a profile
- **THEN** it uses the Classic theme at 100% opacity, also after a reload

#### Scenario: Zero opacity
- **WHEN** background opacity is 0
- **THEN** no fill or border is drawn

### Requirement: Home lists past runs
The Home page SHALL list stored runs in a choice list, newest first, with a date and plan title per choice. The selected run SHALL show its character and counts below the selector. Category verdict counts SHALL align on the right. Each entry SHALL start with the date and time. Open, Export and Delete SHALL act on the chosen run. Delete SHALL name the run and ask for confirmation. Open on an ended run SHALL show it on the card and SHALL leave the character's current run unchanged. Open on an unfinished run of the character SHALL make it the current run, SHALL start again the attempt it left open, and SHALL ask for confirmation while another unfinished run has the card. Open SHALL be unavailable for an unfinished run of another character. The list and its buttons SHALL NOT draw when no runs are stored.

#### Scenario: Reopen an older run
- **WHEN** the player chooses Open on an ended run
- **THEN** the checklist window shows that run, read-only, and the current run is unchanged

#### Scenario: Slider drag
- **WHEN** the player drags Runs to keep through a low value
- **THEN** no run is deleted until the next run starts

#### Scenario: Export an older run
- **WHEN** the player chooses Export on a run
- **THEN** the text window shows that run's export string

#### Scenario: Unfinished run of another character
- **WHEN** the chosen run has not ended and belongs to another character
- **THEN** Open is unavailable and Export and Delete stay available

#### Scenario: Delete the current run
- **WHEN** the player deletes the current run and confirms
- **THEN** the run is gone and the checklist shows the start screen

### Requirement: Run limit setting
The Advanced page SHALL offer a run limit from 5 to 100 runs, with a default of 20, shared by all profiles. Pruning SHALL happen when a run starts and SHALL NOT happen while the setting changes. The debug report SHALL print its value.

#### Scenario: Report shows the limit
- **WHEN** the player runs /ct log
- **THEN** the report names the run limit and the number of stored runs and plans

### Requirement: Open run asks first while a run is active
Open run SHALL ask the player to accept before it opens a run when this character has an unfinished current run that is not the run chosen. The question SHALL say whether the current run leaves the checklist or stays. Without an active run, or for the current run itself, Open run SHALL ask nothing.

#### Scenario: Viewing an ended run
- **WHEN** the player chooses Open run for an ended run while a run is active
- **THEN** a question says the current run stays, and the run opens only after the player accepts

#### Scenario: Replacing a run
- **WHEN** the player chooses Open run for an unfinished run while another run is active
- **THEN** a question says the current run leaves the checklist, and nothing opens until the player accepts

#### Scenario: Nothing active
- **WHEN** this character has no unfinished current run
- **THEN** Open run opens the run without a question

### Requirement: Past runs mark ended runs
The selected run summary SHALL end with `, ended` for an ended run. An unfinished run SHALL carry no such marker.

#### Scenario: Ended and open rows
- **WHEN** Home lists one ended run and one unfinished run
- **THEN** only the ended run's summary ends with `, ended`

### Requirement: Macro follow setting
The settings page SHALL offer "Keep the CT macro on the current step". It SHALL be off by default and stored in the profile. Its help text SHALL say that the macro runs commands only and that the tester still presses a result key. The debug report SHALL show its value as `macroFollow`. Changing it SHALL log `macroFollow on` or `macroFollow off`.

#### Scenario: Default
- **WHEN** the addon loads for the first time
- **THEN** the setting is off and the debug report shows `macroFollow` as off

#### Scenario: Turned on
- **WHEN** the tester turns the setting on during a run, out of combat
- **THEN** the CT macro is set to the current step's commands at once

### Requirement: Saved data carries its shape revision
The addon SHALL keep the shape revision of the saved global table in `dbRev`. A table without it SHALL count as revision 0, the shape of 0.21.0, and SHALL get revision 1 at load with no other change. Each migration SHALL take one revision to the next and SHALL run once. A revision above the one this version writes SHALL be left unchanged.

#### Scenario: Data from 0.21.0
- **WHEN** the addon loads saved data with no `dbRev`
- **THEN** `dbRev` is 1 and every other key is as it was

#### Scenario: Data from a newer version
- **WHEN** the addon loads saved data whose `dbRev` is above its own
- **THEN** `dbRev` keeps its value and the debug log says it was left as it is

### Requirement: Result sounds setting
Appearance SHALL offer a "Play result sounds" checkbox, on by default. `/ct set card.sound on|off` SHALL change it, and the debug report SHALL show its value. When it is off, CheckThat SHALL play and log no result sound; `/ct sound` previews SHALL still play.

#### Scenario: Sounds off
- **WHEN** the player turns Play result sounds off and a step passes
- **THEN** no sound plays and the log has no `sound` line for that step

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

### Requirement: A profile switch is named
Each login SHALL print "Profile in use: <name>." A switch to another profile SHALL print "Profile changed. Profile in use: <name>." in chat and SHALL log `profile changed to <name>`. A switch, a copy and a reset SHALL keep the value of the debug switch. `/ct status` SHALL name the profile in use, and the debug report SHALL show it as `profile`.

#### Scenario: Debug kept
- **WHEN** debug recording is on and the player switches profile
- **THEN** chat names the new profile and debug recording stays on

#### Scenario: Report
- **WHEN** the player opens the debug report
- **THEN** it shows `profile = <name>`

### Requirement: Settings pages use the player's words
The Plans selector SHALL show addon and title with the selected step count and ID underneath. Category checkboxes SHALL show step counts on the right. The Advanced page SHALL label the login self-check "Run addon self-checks after login"; its saved key SHALL stay `loginCheck`. Its help SHALL say that it runs the self-checks the imported plans name, prints one chat line, runs code from other addons and takes effect at the next login. The About page SHALL say "Guide a test run and record evidence for review."

#### Scenario: Plans page
- **WHEN** one plan is imported
- **THEN** its summary shows the step count and "ID" with the digest, and no word "digest"

#### Scenario: Advanced page
- **WHEN** the player opens Advanced
- **THEN** the self-check toggle says "Run addon self-checks after login"

### Requirement: Open run messages say where the run stays
Open run, when it replaces the current run, SHALL ask "Open this run? Your current run leaves the checklist and stays in Past runs." Opening an unfinished run of another character SHALL be refused with a message that names that character, with `|` doubled, and says to log in on it to continue the run, or to export or delete it.

#### Scenario: Replacing the current run
- **WHEN** the player opens another unfinished run of the same character
- **THEN** the question says the current run stays in Past runs

#### Scenario: Another character's open run
- **WHEN** Tester-Realm owns an unfinished run and another character asks to open it
- **THEN** the message says "That run is still open on Tester-Realm." and how to continue it

### Requirement: Removing a plan in Settings
Unload plan on the Plans page SHALL remove the loaded plan and keep its runs, their results and the recent list. It SHALL clear a Start screen or import shown for that plan, redraw the card at once and log `plan removed <addon>`.

#### Scenario: Start screen of the removed plan
- **WHEN** the card shows a plan's Start screen and the player unloads that plan in Settings
- **THEN** the card no longer shows that Start screen and the debug log has `plan removed <addon>`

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

### Requirement: Start and inspect the intended run

CheckThat SHALL use one pending plan for Plans, the checklist and the category picker. A visual start action SHALL ask before replacing an unfinished run and recheck the selection on acceptance. The explicit slash start command keeps its contract.

#### Scenario: Change the plan while a run is active
- **WHEN** a successful import replaces the selected plan
- **THEN** both surfaces name the new plan and start category paging at the beginning
- **AND** a failed import or canceled replacement leaves the previous work intact

#### Scenario: View past results
- **WHEN** the player opens an ended run while a different run is active
- **THEN** results and export identify the viewed run and Return to active run preserves progress

#### Scenario: Inspect settings
- **WHEN** the player opens Home or About
- **THEN** actions and menu triggers fit their content and only real destinations are interactive

### Requirement: Consistent settings and window actions
CheckThat SHALL use the shared Close button for addon windows, explain Settings sections, and present Enable debug recording, Show debug report and Clear recording in order. Home SHALL show past runs. Plans SHALL hold plan selection and start actions. Command rows SHALL distinguish commands and their Run action.

#### Scenario: Review the controls
- **WHEN** a player opens Advanced and inspects Debug
- **THEN** the recording toggle precedes report and clear actions
- **AND** closing Settings leaves the selected profile intact

### Requirement: Settings guidance and diagnostics
About SHALL show getting started instructions and library versions without an extra click. Debug SHALL separate Recording, Debug report and Clear with explanatory text.

#### Scenario: Review support information
- **WHEN** a player opens About
- **THEN** the player can compare embedded and active library versions and switch to CLI
