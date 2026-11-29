## ADDED Requirements

### Requirement: Every literal run of a pattern is checked
For a pattern with two or more literal runs, `ct.py lines` SHALL also look for one source line that holds every run in order, a format conversion standing for the wildcards between and inside runs. A pattern whose longest run is found but whose runs are not SHALL be printed as `partly found` and SHALL stay found, so the summary and exit code do not change. With `--all-runs` it SHALL be counted as not found. A pattern with one literal run SHALL give the same result either way.

#### Scenario: Second half only in another file
- **WHEN** one file has `Log("items: vendor " .. name)`, another has `" -> flagged"`, and the plan asserts `^items: vendor .* %-> flagged$`
- **THEN** `ct lines` prints the line as `partly found` and exits 0 with `--strict`
- **AND** with `--all-runs --strict` it reports the line as not found and exits 1

#### Scenario: Runs across format placeholders
- **WHEN** a file has `("vendor learned: %s (npc %d)"):format(n, id)` and the plan asserts `^vendor learned: .- %(npc (%d+)%)`
- **THEN** `ct lines --all-runs` reports the line as found

#### Scenario: A run only inside a placeholder
- **WHEN** the only source is `("items: vendor %s"):format(x)` and the plan asserts `^items: vendor .* %-> flagged$`
- **THEN** `ct lines --all-runs` reports it as not found, because a run needs at least one character, and half of it, from the line's own text or a value quoted in the same file

#### Scenario: A tagged pattern
- **WHEN** a file has `Log("toast", ("shown %d times"):format(n))` and the plan asserts `^%[toast%] shown %d+ times$`
- **THEN** `ct lines --all-runs` reports the line as found, because the tag is quoted in that file

### Requirement: An alternation group gets a hint
For an asserted pattern that is not found and holds a `(a|b)` group, `ct.py lines` SHALL print that Lua patterns have no alternation, and SHALL NOT expand the group.

#### Scenario: A pattern with an alternation group
- **WHEN** the plan asserts `^popup: (cancel|allow)$` and no source holds `cancel|allow`
- **THEN** `ct lines` reports it as not found and says that Lua patterns have no alternation
