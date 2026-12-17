# plan-coverage Specification

## Purpose
Show addon authors which commands, settings and requirements their plans exercise.

## Requirements

### Requirement: Coverage report
For plans of one addon, `ct.py coverage <plan...> --addon-src <path>` SHALL list all source subcommands and setting keys with usage and matching step IDs. It SHALL report spec requirement names uncovered by steps or sections and reject mixed addons or an empty command inventory.

#### Scenario: Match step text
- **WHEN** an action, setup or cleanup names `/alias subcommand` or a setting key
- **THEN** that step covers the named subcommand or key

#### Scenario: Match state probes
- **WHEN** a state probe names a setting key
- **THEN** that step covers the key

#### Scenario: One unused subcommand
- **WHEN** the addon has three subcommands and the plan uses two
- **THEN** the report lists two as used with their step ids and one as unused

#### Scenario: A fact check covers a setting
- **WHEN** a setting key appears only in a fact assertion
- **THEN** the report lists the setting as used

#### Scenario: Nothing extracted
- **WHEN** the source holds no subcommand
- **THEN** the command fails and says so

### Requirement: Coverage joins run evidence
With `--evidence`, the report SHALL join each plan to its newest finished run of the same addon and plan title. Each used item SHALL be `passed` when a covering step passed, else `failed` when a covering step failed or is unverified, else `never-run`.

#### Scenario: Three outcomes
- **WHEN** one covered item has a passing step, one has a failing step and one has a step the run skipped
- **THEN** they are `passed`, `failed` and `never-run`

### Requirement: Inline slash command inventory

Coverage SHALL include the first word of a literal compared directly with the first parameter of an inline SlashCmdList handler.

#### Scenario: Multiword command

- **WHEN** the handler compares msg with "gaps watch" and "gaps stop"
- **THEN** the inventory includes gaps once

#### Scenario: Unrelated branches

- **WHEN** comparisons with msg appear only outside the handler or in a nested function
- **THEN** the inline handler scan excludes those comparisons
