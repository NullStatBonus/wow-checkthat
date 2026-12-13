## Context
#514 and #515 follow two Forever sessions. An automatic result and a visual decision need distinct evidence.
## Goals / Non-Goals
Exercise real producer and consumer callbacks across reload. Keep visual judgment with the player. Rego sees change metadata and cannot test client event timing.
## Decisions
Run the existing quality checks before simulation. Reject conflicting verdict checkboxes on purpose-tagged plans. Check automatic attribution for strict comparisons. Keep the synthetic flow check for other plans.
## Risks / Trade-offs
Runtime version changes after installation still require a UI reload. The simulated readings do not prove rendering.
Return a change flag with the foreground result. Refresh an open tracker once per background batch when there is no foreground refresh. Keep the existing half-second timer.
The compiler alone stamped revision 5 for background checks (#517). Stamp the shared copy so comparisons match the imported plan while retaining revision 1 bytes.
