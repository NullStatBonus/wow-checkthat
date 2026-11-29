## MODIFIED Requirements

### Requirement: Step may call an entry
A step MAY hold `call: {addon, entry, args}`, an auto step or a step the player judges. `addon` and `entry` SHALL be names of the same form as a fact's addon and key, and `args` SHALL be a list of at most 8 strings, numbers or booleans. Validation SHALL reject any other field or shape, in the game and in the tools. The entry SHALL run once when the step's attempt opens, outside combat. A call refused in combat SHALL run again in the same attempt once combat ends, before the step's checks are next judged, and the attempt SHALL record `callWait` while it waits; on a player step its fact SHALL be judged with the step's other checks when the player gives a result. A call on a step that is not auto is plan revision 4: `ct compile` SHALL write `needs: 4` for it.

#### Scenario: Call on a manual step
- **WHEN** a step with `verify: [player, assertions]` has `call: {addon: KeepThat, entry: add, args: [2, 3]}` and a fact check `entry.add eq 5`
- **THEN** validation passes, the entry runs once when the step opens, and the player's Pass records a pass with evidence matched

#### Scenario: A wrong answer on a player step
- **WHEN** the same step checks `entry.add eq 6`
- **THEN** the player's Pass records a fail

#### Scenario: A call that opens in combat
- **WHEN** a step with a call opens while the player is in combat, and combat then ends
- **THEN** the first fact is `refused: in combat`, the attempt holds `callWait`, the entry runs again in the same attempt, and the step is judged with the new fact

### Requirement: A check may carry a value to a later step
A `log` assertion with a `pattern` MAY give `capture`, a name of a letter then up to 31 letters, digits or `_`. It SHALL NOT combine with `absent` or `count`. When the check passes in a recorded result, CheckThat SHALL keep the first capture of its pattern on the last matching line of its window (the whole match when the pattern has none), cut to 80 characters, on the attempt as `captures`. A check of a later step SHALL read it as `{name}` in `equals`, `contains`, `pattern` (with its magic characters escaped), and a fact or state `value`; a filled value SHALL compare as the type of what the check reads (a number for a number, true or false for a boolean, text for text and for `contains` and `matches`). A pattern or `matches` value that reads a capture SHALL stay within 200 characters with each value at 160 characters (80, escaped), or validation SHALL refuse it. Only a name the plan captures SHALL be a placeholder. Only a capturing step whose result is pass or partial SHALL give its value, from the attempt that holds that result, and the value SHALL survive `/reload`. A check that reads a capture with no value SHALL be unverified with "no value for {name}: no step of this run captured it". Validation SHALL refuse a bad name, a capture on another kind of check, a name captured twice, and a check that reads a name in or before the step that captures it. `capture` is plan revision 4.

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
