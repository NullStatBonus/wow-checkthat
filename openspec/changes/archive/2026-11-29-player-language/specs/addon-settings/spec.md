## ADDED Requirements

### Requirement: Settings pages use the player's words
The Plans page SHALL list each plan as "<addon>: <title> (<n> steps, ID <digest>)". The Advanced page SHALL label the login self-check "Run addon self-checks after login"; its saved key SHALL stay `loginCheck`. Its help SHALL say that it runs the self-checks the imported plans name, prints one chat line, runs code from other addons and takes effect at the next login. The About page SHALL say "Guides you through in-game test plans for WoW addons and records evidence for review."

#### Scenario: Plans page
- **WHEN** one plan is imported
- **THEN** its line shows the step count and "ID" with the digest, and no word "digest"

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
