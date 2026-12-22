## MODIFIED Requirements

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

### Requirement: Past runs mark ended runs
The selected run summary SHALL end with `, ended` for an ended run. An unfinished run SHALL carry no such marker.

#### Scenario: Ended and open rows
- **WHEN** Home lists one ended run and one unfinished run
- **THEN** only the ended run's summary ends with `, ended`

### Requirement: Settings pages use the player's words
The Plans selector SHALL show addon and title with the selected step count and ID underneath. Category checkboxes SHALL show step counts on the right. The Advanced page SHALL label the login self-check "Run addon self-checks after login"; its saved key SHALL stay `loginCheck`. Its help SHALL say that it runs the self-checks the imported plans name, prints one chat line, runs code from other addons and takes effect at the next login. The About page SHALL say "Guide a test run and record evidence for review."

#### Scenario: Plans page
- **WHEN** one plan is imported
- **THEN** its summary shows the step count and "ID" with the digest, and no word "digest"

#### Scenario: Advanced page
- **WHEN** the player opens Advanced
- **THEN** the self-check toggle says "Run addon self-checks after login"

### Requirement: Removing a plan in Settings
Unload plan on the Plans page SHALL remove the loaded plan and keep its runs, their results and the recent list. It SHALL clear a Start screen or import shown for that plan, redraw the card at once and log `plan removed <addon>`.

#### Scenario: Start screen of the removed plan
- **WHEN** the card shows a plan's Start screen and the player unloads that plan in Settings
- **THEN** the card no longer shows that Start screen and the debug log has `plan removed <addon>`

## ADDED Requirements

### Requirement: Settings guidance and diagnostics
About SHALL show getting started instructions and library versions without an extra click. Debug SHALL separate Recording, Debug report and Clear with explanatory text.

#### Scenario: Review support information
- **WHEN** a player opens About
- **THEN** the player can compare embedded and active library versions and switch to CLI
