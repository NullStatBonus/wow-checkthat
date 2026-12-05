## MODIFIED Requirements

### Requirement: Runner scans addon files for Lua 5.1 differences
Before any addon file runs, the runner SHALL scan every file the TOC loads, XML and libraries included, with `tools/lua51_check.lua`. A finding SHALL fail the load step with the text `file:line: message` and no addon file SHALL run, except a warning. The scanner SHALL report `goto` used as a statement, `::name::` labels, the `\x`, `\z` and `\u{` escapes in short strings, any other escape Lua 5.1 does not know (such as `\M`) and, for the whole numeral, the `LL`, `ULL` and `i` number suffixes, hex numbers with a fraction or `p` exponent, `0b` binary numbers and `_` inside a number, and a `[[` nested inside a level-0 long string or comment, each with its own message. The escape findings SHALL be warnings: the game reads such an escape as the plain letter and loads the file. The runner SHALL load a file with a warning from the text Lua 5.1 reads (each such backslash dropped, lines unchanged), and SHALL put the warnings in its result as `warnings`. It SHALL count `\r\n`, `\n\r` and a lone `\r` as one line end, so a `--` comment ends at any of them. It SHALL skip comments and long strings, and SHALL accept `goto` used as a name, including after `=`, `,`, `(`, `return` or an operator.

#### Scenario: A file uses goto
- **WHEN** an addon file holds a `goto` statement
- **THEN** the load step fails with the file, the line and a message that Lua 5.1 rejects goto

#### Scenario: goto as a name
- **WHEN** a file holds `local goto = 1`
- **THEN** the scan reports nothing

#### Scenario: goto name before a call
- **WHEN** a file holds `local x = goto` and `foo()` on the next line
- **THEN** the scan reports nothing

#### Scenario: Nested long bracket
- **WHEN** a `[[ ]]` string or comment holds another `[[`
- **THEN** the scan reports that Lua 5.1 rejects the nesting, and `[=[ ]=]` is not reported

#### Scenario: Comments and long strings
- **WHEN** `goto`, a label or an escape appears only in a comment or a long string
- **THEN** the scan reports nothing

#### Scenario: An escape the game reads as a letter
- **WHEN** an addon file holds `"Interface\Minimap"` and `"\x41"`
- **THEN** the file loads, the strings are `"InterfaceMinimap"` and `"x41"` as in the game, and `warnings` names each escape with its file and line

## ADDED Requirements

### Requirement: Runner reports game calls that answered nothing
The runner SHALL record each call to a client stub that answers nothing made by code in the addon folder, libraries included, test and hooks files left out, a call whose caller is lost to a tail call included. Its result SHALL hold `emptyCalls`: one `{name, count, args}` per function, where `args` are the first call's plain arguments. A mocked function SHALL NOT be listed.

#### Scenario: The report is advisory
- **WHEN** `ct test` or `ct offline` runs an addon with empty calls and scan warnings
- **THEN** it prints both, most called first, and its counts and exit code do not change

#### Scenario: Counts and the first arguments
- **WHEN** addon code calls `GetCVar("minimapZoom")` twice and `C_Map.GetMapInfo` is mocked
- **THEN** `emptyCalls` holds GetCVar with count 2 and args `["minimapZoom"]`, and no C_Map.GetMapInfo

#### Scenario: Test code
- **WHEN** a hook function outside the addon calls `GetCVar("fromTest")`
- **THEN** that call is not counted

### Requirement: Recordings suggest the CTProbe lines for what answered nothing
`ct recordings --suggest FOLDER` SHALL run the addon's ct tests and print a `/ctp record <call>` line for each listed call CTProbe can record (a Get, Is, Has, Can, Num or Unit name, not on CTProbe's acting list, plain arguments, no `player` or `pet` unit), and a "left out" line with the reason for the rest. It SHALL write no file.

#### Scenario: Suggest
- **WHEN** `ct recordings --suggest` runs on an addon whose test answered nothing for `GetCVar("minimapZoom")` and `UnitLevel("player")`
- **THEN** it prints `/ctp record GetCVar("minimapZoom")` and a left-out line for UnitLevel that says to mock it
