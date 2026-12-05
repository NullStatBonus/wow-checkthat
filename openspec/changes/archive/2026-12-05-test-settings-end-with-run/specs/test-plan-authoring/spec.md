## ADDED Requirements

### Requirement: The integration contract keeps test settings inside a run
`docs/agent-integration.md` SHALL require an addon that changes settings for a run to give back exactly the player's settings on every run end (`ended`, `replaced`, `deleted`) and at login when no run is open, CheckThat is missing, or CheckThat has no `OnRun`. It SHALL require the copy to be put aside once per run, test settings turned on by hand to stay, and recorded data to stay. It SHALL give `ct test` templates that prove each case by comparing the whole settings table.

#### Scenario: Contract states the rule
- **WHEN** an agent reads the contract at doc 6 or later
- **THEN** Rules holds "Test settings never outlive a run" and Tests holds a test for each end reason, a reload during the run, login with no run open, login without CheckThat, login with a CheckThat without `OnRun`, and test settings turned on by hand

#### Scenario: Old stamp after the rule
- **WHEN** `ct validate` runs in a repository whose stamp says `doc 5`
- **THEN** it warns that doc 5 is behind the toolkit's doc 6 and exits 0
