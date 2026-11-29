## MODIFIED Requirements

### Requirement: Collection reads saved variables without luajit and follows the plan
The collector SHALL decode saved-variables files with a pure-Python reader that gives the same JSON as `tools/sv2json.lua`. Given a plan, it SHALL collect the saved-variables files that define the plan's `logs.*.global` names, the plan's addon file and CheckThat's own file; without a plan it SHALL collect the default addon list. It SHALL print each source file's path, modified time and age, and SHALL warn about a plan global that no file defines. It SHALL accept a screenshot time slack in seconds (default 2). The reader and `tools/sv2json.lua` SHALL normalize a table's children before they decide it is an array (an array only when the surviving keys are exactly 1..N), SHALL resolve two keys with the same text by one rule (a string key beats a number key, a number key beats a boolean key, the greater number wins), and SHALL load only text chunks. The reader SHALL accept a backslash before CR, LF, CR-LF or LF-CR in a string as one newline.

#### Scenario: A plan for another addon
- **WHEN** a plan's log names a global that only a made-up addon's file defines
- **THEN** `collect --plan` copies that file and no unrelated addon's file

#### Scenario: A global nobody defines
- **WHEN** a plan names a global that no collected file defines
- **THEN** `collect` warns and names the global

#### Scenario: Reader and luajit agree
- **WHEN** both read the same fixture
- **THEN** the JSON text is identical

#### Scenario: Slack
- **WHEN** a screenshot lies 1 second outside an attempt and the slack is 0
- **THEN** it counts as matching no attempt

#### Scenario: A dropped first child
- **WHEN** a table's first child is deeper than the depth limit and its second child survives
- **THEN** both readers write an object with the key `"2"`, not an error

#### Scenario: One key text twice
- **WHEN** a table has `[1]="a"` and `["1"]="b"`
- **THEN** both readers write `{"1":"b"}`

#### Scenario: Backslash before CR-LF
- **WHEN** a string has a backslash, then CR-LF
- **THEN** both readers read one newline

#### Scenario: Bytecode
- **WHEN** a saved-variables file holds a bytecode chunk
- **THEN** `tools/sv2json.lua` and `tools/replay_sv.lua` fail with "wrong mode" and read nothing
