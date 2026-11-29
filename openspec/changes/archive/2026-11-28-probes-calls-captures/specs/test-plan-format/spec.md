## MODIFIED Requirements

### Requirement: Assertions and probes are typed
Assertions SHALL be `log` (named log source, one of equals, contains, pattern, with scope attempt, run or session, optional absent, optional `capture`), `log-sequence` (ordered matchers, and an item after the first MAY give `within`), or `state` (probe from a closed registry: addon-loaded, global-value, frame-shown, money, bag-free-slots, item-count, frame-text, bind-location, in-combat; operator; value). A `state` assertion MAY give `name` (an addon, a global or a frame), `path` (a dotted field of a table global), `id` (the item of `item-count`, a number) and `bag` (the one bag of `bag-free-slots`, a whole number). Scope `attempt` reads the lines written after the step's attempt opened, `run` the lines written after the current run started (across `/reload`), and `session` the whole retained log. Any assertion MAY be `diagnostic`, recorded but never gating. `verify` SHALL be a set of `player`, `assertions`, `reviewer`; `assertions` requires assertions to exist and vice versa; `reviewer` requires reviewer text kept verbatim.

#### Scenario: Unknown probe
- **WHEN** an assertion names a probe absent from the registry
- **THEN** validation fails

#### Scenario: Ordered evidence
- **WHEN** a step needs "off" logged before "on"
- **THEN** a `log-sequence` passes only if the lines appear in that order inside the attempt window

#### Scenario: Run scope accepted
- **WHEN** a log assertion sets `scope: run`
- **THEN** `ct validate` and plan import accept it

#### Scenario: Unknown scope
- **WHEN** an assertion sets `scope: forever`
- **THEN** validation fails with "bad scope"

### Requirement: Step may call an entry
A step MAY hold `call: {addon, entry, args}`, an auto step or a step the player judges. `addon` and `entry` SHALL be names of the same form as a fact's addon and key, and `args` SHALL be a list of at most 8 strings, numbers or booleans. Validation SHALL reject any other field or shape, in the game and in the tools. The entry SHALL run once when the step's attempt opens, outside combat; on a player step its fact SHALL be judged with the step's other checks when the player gives a result. A call on a step that is not auto is plan revision 4: `ct compile` SHALL write `needs: 4` for it.

#### Scenario: Call on a manual step
- **WHEN** a step with `verify: [player, assertions]` has `call: {addon: KeepThat, entry: add, args: [2, 3]}` and a fact check `entry.add eq 5`
- **THEN** validation passes, the entry runs once when the step opens, and the player's Pass records a pass with evidence matched

#### Scenario: A wrong answer on a player step
- **WHEN** the same step checks `entry.add eq 6`
- **THEN** the player's Pass records a fail

## ADDED Requirements

### Requirement: The hearthstone and combat probes
`bind-location` SHALL read `GetBindLocation()`, the place the Hearthstone is bound to, as text cut to 80 characters. `in-combat` SHALL read `InCombatLockdown()` as true or false. Each SHALL answer nil for a missing function, a raising call, a value the game hides (`issecretvalue`) and an answer of the wrong type, and a nil answer SHALL leave the check unverified whatever the operator. Neither SHALL be protected, change any state, or write anything. Both probes are plan revision 4: `ct compile` SHALL write `needs: 4` for a plan with a state check that names one.

#### Scenario: Out of combat
- **WHEN** a state assertion names `in-combat` with `op: eq` and `value: false`, and the game says the player is not in combat
- **THEN** the check passes, and it is unverified when the game cannot say

#### Scenario: Hearthstone place
- **WHEN** a state assertion names `bind-location` with `op: eq` and `value: Goldshire`, and the game answers `Ironforge`
- **THEN** the check fails and its outcome holds `observed: Ironforge`

### Requirement: A check may carry a value to a later step
A `log` assertion with a `pattern` MAY give `capture`, a name of a letter then up to 31 letters, digits or `_`. It SHALL NOT combine with `absent` or `count`. When the check passes in a recorded result, CheckThat SHALL keep the first capture of its pattern on the last matching line of its window (the whole match when the pattern has none), cut to 80 characters, on the attempt as `captures`. A check of a later step SHALL read it as `{name}` in `equals`, `contains`, `pattern` (with its magic characters escaped), and a fact or state `value`; a value that is only `{name}` SHALL read as a fact value does. Only a name the plan captures SHALL be a placeholder. The value SHALL be the one of the latest attempt with a result of the capturing step in this run, and SHALL survive `/reload`. A check that reads a capture with no value SHALL be unverified with "no value for {name}: no step of this run captured it". Validation SHALL refuse a bad name, a capture on another kind of check, a name captured twice, and a check that reads a name in or before the step that captures it. `capture` is plan revision 4.

#### Scenario: A value kept across a reload
- **WHEN** a step's check `pattern: '^%[ct%] run exported (%S+)$'` with `capture: runid` passes, the player reloads, and a later step checks `equals: '[ct] resumed run {runid} after load'`
- **THEN** the later check passes only for the line with the same run id

#### Scenario: No value
- **WHEN** the capturing step was undone, or its check did not pass
- **THEN** the later check is unverified and says that no step of this run captured the value

#### Scenario: Read too early
- **WHEN** a step reads `{npc}` and only a later step captures `npc`
- **THEN** validation fails

#### Scenario: A plan without capture
- **WHEN** a plan without `capture` checks `contains: '{npc}'`
- **THEN** the check looks for the text `{npc}` as before, and `ct compile` writes no `needs` for it
