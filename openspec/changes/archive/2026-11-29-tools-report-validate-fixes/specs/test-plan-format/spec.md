## MODIFIED Requirements

### Requirement: Display text uses native formatting
Text a player sees (preamble, handoff, category, section and step titles, category and section intros, setup, action text, expect, notes) SHALL use the game's own formatting: color codes such as |cffffd100text|r for emphasis. It SHALL NOT use Markdown. Validation SHALL reject backticks and double asterisks in those fields, in the compiler and on import. Titles and section names SHALL be plain text. A literal pipe SHALL be written as two pipes.

#### Scenario: Markdown in a category
- **WHEN** a category title holds backticks or a category intro holds `**`
- **THEN** `ct.py validate` rejects the plan, as import does, and the converter that `ct.py from-md` runs turns both into native text

#### Scenario: Markdown rejected
- **WHEN** a step's action text contains a backtick or double asterisks
- **THEN** validation fails and names the field

#### Scenario: Converter output
- **WHEN** a legacy item contains bold text and a code span
- **THEN** the converted step uses a gold color code for the bold text and a light blue color code for the code span

### Requirement: A check may carry a value to a later step
A `log` assertion with a `pattern` MAY give `capture`, a name of a letter then up to 31 letters, digits or `_`. It SHALL NOT combine with `absent` or `count`. When the check passes in a recorded result, CheckThat SHALL keep the first capture of its pattern on the last matching line of its window (the whole match when the pattern has none), cut to 80 characters, on the attempt as `captures`. A check of a later step SHALL read it as `{name}` in `equals`, `contains`, `pattern` (with its magic characters escaped), and a fact or state `value`; a filled value SHALL compare as the type of what the check reads (a number for a number, true or false for a boolean, text for text and for `contains` and `matches`). A pattern or `matches` value that reads a capture SHALL stay within 200 bytes, counted as the game counts them (a two-byte letter counts two), with each value at 160 characters (80, escaped), or validation SHALL refuse it. Only a name the plan captures SHALL be a placeholder. Only a capturing step whose result is pass or partial SHALL give its value, from the attempt that holds that result, and the value SHALL survive `/reload`. A check that reads a capture with no value SHALL be unverified with "no value for {name}: no step of this run captured it". Validation SHALL refuse a bad name, a capture on another kind of check, a name captured twice, and a check that reads a name in or before the step that captures it. `capture` is plan revision 4.

#### Scenario: A value kept across a reload
- **WHEN** a step's check `pattern: '^%[ct%] run exported (%S+)$'` with `capture: runid` passes, the player reloads, and a later step checks `equals: '[ct] resumed run {runid} after load'`
- **THEN** the later check passes only for the line with the same run id

#### Scenario: No value
- **WHEN** the capturing step was undone or rerun, its check did not pass, or its result is fail, unverified or skip (also after a Redo that did not pass)
- **THEN** the later check is unverified and says that no step of this run captured the value

#### Scenario: Read too early
- **WHEN** a step reads `{npc}` and only a later step captures `npc`
- **THEN** validation fails

#### Scenario: A plan without capture
- **WHEN** a plan without `capture` checks `contains: '{npc}'`
- **THEN** the check looks for the text `{npc}` as before, and `ct compile` writes no `needs` for it

#### Scenario: A filled value keeps the type of what it is compared with
- **WHEN** a captured `007` is compared with `eq` to a frame's text `007`, and a captured `5102` to a fact `5102`
- **THEN** both pass: the text stays text, and the number compares as a number
