## Context

Twenty small text issues across the card, chat and settings. All are player-facing strings through `L[...]`; none changes saved data, the plan format or the log.

## Decisions

- **Menu, not Plan.** The header menu holds Import, End run and Clear plan: two of three act on the run, so "Plan" would mislead. "Menu" names the control without claiming a scope. Code names (`Card.RunMenu`, `headBtn`) stay.
- **Unverified reasons.** `Card.Why(why, addon)` maps the English reason from `Model/Evidence.lua` to a translated sentence: an exact table first, then patterns for the reasons that carry a value (sequence item, count, capture name, pattern problem, rolled-over log). The log and the report keep the English reason. An unknown reason says "check /ct log for details", where the debug log line `step <id> ... : <reason>` holds it.
- **Addon name in debug hints.** The hint uses the plan's addon (`ctx.plan.addon`), with `|` doubled.
- **Slash line.** One sentence for the result and one for the evidence, each its own `L[]` key, built at call time so a locale file applies. The two whole sentences are joined with a space, as the start screen joins its notes: no sentence is built from parts, so a translator owns each one. A key for every result and evidence pair (25) would add nothing a translator needs. An unknown value from a newer version keeps its English word.
- **Deferred checks.** "(checked when the step gets its result)" covers a button, a key, `/ct` commands and an automatic timeout.
- **Open run question.** "Your current run leaves the checklist and stays in Past runs." It stays until Runs to keep deletes it; the Advanced help already says so.
- **Tooltips.** `OnEnter`/`OnLeave` with `GameTooltip` through `Adapter.Tooltip`, the same pattern as the title and the tracker segments.

## Non-Goals

- No translation files; only English keys change.
- Requirement names in specs stay (for example "Run menu control"), so links stay stable.
