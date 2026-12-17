## Context
The settings sandbox already executes the needed definitions. The Battle.net TOC uses different casing from the shared Lua file.

## Goals
Resolve existing definitions once and preserve custom overrides. Support exact stat samples and game identity.

## Decisions
Require a verified registration sequence and matching function origins. Accept inherited narration only when the installed source function matches. Reuse the Battle.net account reader and local invite list.

## Risks
Fixture samples do not establish the native combat formulas. A recorded invitation does not prove server acceptance.

## Non-Goals
Native calibration remains under #547. Existing attack power secrecy is tracked in #853.
