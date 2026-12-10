# Spec Delta

## ADDED Requirements

### Requirement: Validation warns about multi-instruction Do or Expect strings
When a plan declares `purpose`, `ct.py validate` SHALL warn, without failing and naming the step ID, when a non-`copy-slash` `action.text` string or an `expect` string contains more than one sentence or instruction, advising the author to split it into separate steps or a 2–6 item list. A `notes` field containing `on purpose` SHALL suppress the warning for that step. Plans without `purpose` SHALL receive no warning.

#### Scenario: Multi-sentence action string
- **WHEN** a plan with `purpose: feature` has a step whose `action.text` is `"Open your bags. Move an item to another slot. Click Run."`
- **THEN** `validate` prints a warning naming the step and suggesting separate steps or a list, and exits zero

#### Scenario: Action written as a list
- **WHEN** the same step writes `action.text` as a three-item YAML list of single sentences
- **THEN** `validate` prints no multi-instruction warning

#### Scenario: Plan without purpose
- **WHEN** a plan without `purpose` has a multi-sentence `action.text` string
- **THEN** `validate` prints no multi-instruction warning

### Requirement: Validation warns about overly long player sentences
When a plan declares `purpose`, `ct.py validate` SHALL warn, without failing and naming the step ID, when any single sentence or list item in `action.text` (excluding `copy-slash`) or `expect` exceeds 25 words (after stripping WoW color codes). Plans without `purpose` SHALL receive no warning.

#### Scenario: Complex action sentence
- **WHEN** a plan with `purpose: feature` has an `action.text` sentence of 32 words
- **THEN** `validate` prints a warning naming the step and word count, advising shorter active sentences, and exits zero

#### Scenario: Short active sentence
- **WHEN** each sentence or list item in `action.text` and `expect` has 25 words or fewer
- **THEN** `validate` prints no sentence-length warning

### Requirement: Validation warns when a manual step could be automatic
When a plan declares `purpose`, `ct.py validate` SHALL warn, without failing and naming the step ID, when a non-`auto` step has at least one required assertion (not `diagnostic: true`) and has no `notes` explaining why player judgment is still needed. Plans without `purpose` SHALL receive no warning.

#### Scenario: Manual step with required log assertion
- **WHEN** a plan with `purpose: foundation` has a manual step with `verify: [player, assertions]` and a required `log` assertion, and no `notes`
- **THEN** `validate` prints a warning naming the step and asking whether it can be `auto: true` (or to note the visual check in `notes`), and exits zero

#### Scenario: Manual step with visual check noted
- **WHEN** the same step includes a `notes` line explaining the visual check (for example `"Player verifies tooltip layout."`)
- **THEN** `validate` prints no auto-candidate warning

### Requirement: Validation warns when a manual step omits a press prompt
When a plan declares `purpose`, `ct.py validate` SHALL warn, without failing and naming the step ID, when a manual step (`auto` not true) has an `expect` whose text does not end with a button-press instruction (such as `Press Pass.`). Plans without `purpose` SHALL receive no warning.

#### Scenario: Manual step missing Press Pass
- **WHEN** a plan with `purpose: feature` has a manual step with `expect: "A tooltip appears."`
- **THEN** `validate` prints a warning naming the step and advising ending `expect` with `"Press Pass."`, and exits zero

#### Scenario: Manual step ending with Press Pass
- **WHEN** the manual step ends with `"Press Pass."` (or a final list item ending with `"Press Pass."`)
- **THEN** `validate` prints no press-prompt warning

### Requirement: Validation warns about long absence timeouts
When a plan declares `purpose`, `ct.py validate` SHALL warn, without failing and naming the step ID, when an `auto: true` step with an `absent` or `missing` assertion sets `timeout` above 60 seconds without a `notes` entry explaining why the longer wait is needed. Plans without `purpose` SHALL receive no warning.

#### Scenario: Absence check with 120s timeout and no note
- **WHEN** an `auto: true` step with `absent: true` has `timeout: 120` and no `notes`
- **THEN** `validate` prints a warning naming the step and advising a timeout of 60 seconds or less (or documenting the reason in `notes`), and exits zero

#### Scenario: Absence check with 60s timeout
- **WHEN** the same step has `timeout: 60`
- **THEN** `validate` prints no absence-timeout warning
