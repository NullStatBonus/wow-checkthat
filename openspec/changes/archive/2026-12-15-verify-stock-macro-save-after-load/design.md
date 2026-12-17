## Context
The stock Era editor is loaded on demand.
## Goals
Reuse the level 9 editor scenario and preserve the startup classification.
## Decisions
Check the source path, replacement before ADDON_LOADED, stable reload and exact edited text dispatched to EditMacro. Require positive probe output before recording a verified replacement.
## Risks
Interception checks dispatch only.
## Non-Goals
Macro persistence remains separate (#863). No new stock behavior is implemented (#753).
