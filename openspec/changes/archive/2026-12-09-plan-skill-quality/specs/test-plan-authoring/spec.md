# Spec Delta

## MODIFIED Requirements

### Requirement: Skill asks before it assumes
The skill SHALL inspect the scope, addon source, TOC files, debug log, and unit-test coverage first, then ask only for the decisions the repository does not settle (scope when not given, target addon, characters/roles, output path, locale, purpose/depth, clients, evidence gaps, settings). It SHALL group related open decisions into at most two short turns with a reason and a repo-backed recommended default, SHALL state what it inferred from code, SHALL suggest `plans/` as the output path, and SHALL NOT guess an author choice without confirmation.

#### Scenario: No scope given
- **WHEN** the author starts the skill without naming a scope
- **THEN** the skill asks whether to use the current branch, a diff, or the session

#### Scenario: Default output path
- **WHEN** the skill asks where to write the plan
- **THEN** it suggests `plans/` and accepts another path

#### Scenario: Scope answers a question
- **WHEN** the OpenSpec change and addon TOCs already name the addon, slash prefix, clients, and debug log
- **THEN** the skill states those inferred facts and asks only for the remaining author choices

#### Scenario: One question per turn
- **WHEN** the author asks to go one question at a time
- **THEN** the skill asks one question and waits for the answer before the next

#### Scenario: Grouped interview with defaults
- **WHEN** several author choices remain open after inspecting the repository
- **THEN** the skill groups them into a concise list with recommended defaults rather than spending one turn per trivial field

### Requirement: Skill finds the plan tools from any install
The skill SHALL locate `tools/ct.py`, `schema/test-plan.schema.json`, and `CheckThat/Model/Plan.lua` in the bundle installed beside it, else in the checkout two folders above it. A path SHALL count as a root only when all three exist under it. The skill SHALL NOT require or read `docs/test-plan.md` when authoring plans for another addon. If it cannot find the root, it SHALL ask the author for the CheckThat path and SHALL NOT assume the working directory is the CheckThat repository.

#### Scenario: Installed to the user's skills folder
- **WHEN** the author ran `make install-skill`, then removed or moved the checkout, and starts the skill in another addon repository
- **THEN** the skill finds the bundled tools and drafts without asking for a path

#### Scenario: Path unknown
- **WHEN** no bundle exists beside the skill and the tools are not in a checkout above it
- **THEN** the skill asks for the CheckThat checkout path before drafting

#### Scenario: CheckThat manual checklist skipped
- **WHEN** the skill starts for any addon
- **THEN** it does not read `docs/test-plan.md`

### Requirement: Author reviews by bulk or step by step
Before writing YAML, the skill SHALL present a compact Plan Blueprint table for approval. Once the blueprint is approved, the skill SHALL draft the plan (whole plan for small plans, section by section for larger plans, or one step at a time when the author asks) and apply only changes the author accepts. A rejected new step SHALL stay out of the plan. A rejected edit to an accepted step SHALL leave that step unchanged. After drafting, the skill SHALL run the handoff gate, show coverage gaps and rubric findings, and compile each plan.

#### Scenario: Blueprint approved before YAML
- **WHEN** the interview finishes
- **THEN** the skill shows the Plan Blueprint table and waits for approval before writing YAML

#### Scenario: Step-by-step review
- **WHEN** the author chooses step by step
- **THEN** the skill shows each step with its evidence choice and client tags and applies only the changes the author accepts

#### Scenario: Step rejected
- **WHEN** the author rejects a drafted step
- **THEN** the skill leaves it out and moves on

#### Scenario: Edit rejected
- **WHEN** the author rejects a change to an accepted step
- **THEN** the step stays as accepted

### Requirement: Skill sets auto and manual steps apart
The skill SHALL default every step to `auto: true` (`verify: [assertions]`) whenever unconditional log lines, facts, or state probes can settle the step alone, leaving a step manual only when human judgment is required (visuals, sound, or unlogged behavior). It SHALL end the `expect` text of every manual step with the button press it needs (for example `Press Pass.`), SHALL default an auto step's `timeout` to 120 seconds (or 60 seconds or less for absence checks unless a longer window is justified in `notes`), and SHALL explain that the timeout counts from when the step opens.

#### Scenario: Unconditional log line available
- **WHEN** a step's expected outcome writes an unconditional log line or fact and needs no visual check
- **THEN** the skill drafts it with `auto: true` and `verify: [assertions]`

#### Scenario: Manual step text
- **WHEN** the skill drafts a manual step
- **THEN** its `expect` text ends with the press that records the result

## ADDED Requirements

### Requirement: Skill uses progressive disclosure
`skills/ct-test-plan/SKILL.md` SHALL stay a concise core workflow with a mode router (new plan vs revise after a run) and SHALL move specialized guidance into on-demand sibling files (`schema-cheatsheet.md`, `plan-shapes.md`, `offline.md`, `revise.md`) that the agent reads only when the current task needs them. `reference.md` SHALL serve as a deduplicated review rubric and CheckThat-specifics lookup.

#### Scenario: New feature plan without offline block
- **WHEN** an author drafts a feature plan without an `offline:` block
- **THEN** the skill reads `SKILL.md` and `schema-cheatsheet.md`, and does not load `revise.md`, `offline.md`, or the full `schema/test-plan.schema.json` upfront

#### Scenario: Plugin build rewrites skill names across sibling guides
- **WHEN** `make build-plugin` packages `skills/ct-test-plan`
- **THEN** every `.md` file in the packaged skill folder has `ct-test-plan` and `ct-verify` rewritten to `plan` and `verify`

### Requirement: Skill approves a plan blueprint before drafting
Before generating YAML, the skill SHALL present a Plan Blueprint table with one row per scope item or pillar showing: target layer (unit test, offline step, or in-game step), step title, auto vs manual, evidence source, and clients. The author SHALL confirm or adjust the blueprint before drafting begins.

#### Scenario: Blueprint separates unit, offline, and in-game checks
- **WHEN** a scope mixes pure Lua logic, an unconditional log event, and a UI layout check
- **THEN** the blueprint maps them to unit/offline, auto in-game, and manual in-game respectively before YAML is written

### Requirement: Bundled examples follow current authoring rules
Every YAML example shipped in `skills/ct-test-plan/` SHALL pass `ct.py validate` with zero errors and zero warnings (including wording, size, version, and quality warnings) and replay cleanly. The shipped examples SHALL demonstrate `auto: true`, `fact` assertions, list checkboxes (`action.text` as a list), `errors` (`scope: run`), and an `offline:` block.

#### Scenario: Shipped examples pass all checks
- **WHEN** `ct.py validate` and `ct.py replay-flow` run on every `skills/ct-test-plan/*.yaml` file
- **THEN** every file passes with zero errors and zero warnings

### Requirement: Skill has a repeatable evaluation suite
The repository SHALL include an evaluation suite under `evals/ct-test-plan/` containing representative authoring scenarios, fixture addon sources, a quality rubric, and a deterministic scoring script that runs `ct.py validate`, `replay-flow`, `lines`, and rubric checks against generated plans.

#### Scenario: Score a generated plan
- **WHEN** the evaluation scorer runs on a directory of generated plan YAML files
- **THEN** it reports pass/fail counts for schema validity, warnings, checklist breakdown, auto-step ratio, and sentence simplicity
