## ADDED Requirements

### Requirement: Preserve player authority across checklist views
The checklist SHALL keep the active question, evidence state and result controls accessible. Secondary actions, sample controls, stale prompts and navigation SHALL NOT record verdicts or execute protected commands.

#### Scenario: Return from a report
- **WHEN** a player filters the checklist, expands a category, inspects a report and closes it
- **THEN** the previous selection, expansion and scroll position are restored and current evidence is shown

#### Scenario: Input belongs to the visible surface
- **WHEN** an editor, menu, confirmation or combat interrupts keyboard navigation
- **THEN** an underlying or protected action cannot fire and Escape dismisses the current focus or surface first

#### Scenario: Keep the runner independent
- **WHEN** the offline tools load a previously compiled plan without the player addon libraries
- **THEN** the same calls, verdicts and resume state remain available
