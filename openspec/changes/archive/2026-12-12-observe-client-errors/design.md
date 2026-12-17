## Context
The saved warning confirms an open run. No stack identifies the cause. Both reviewed clients call DisplayMessageInternal for errors and warnings.
## Goals / Non-Goals
Keep global handler ownership with the client. Preserve BugGrabber counter sampling. Verify the live result separately under #509.
## Decisions
Use a single secure post-hook per frame. Read error messages and stacks only during runs. Check the handler identity for replacement. Keep the previous chain on clients without the frame API.
## Risks / Trade-offs
A handler that already swallows errors before the first observation can hide them. A failed registration must leave coverage unavailable.

## Background evidence
The previous run supplied two positions before reload and none in the final attempts. Report restored state at load in an active run. Call a fresh position entry when the final attempt opens. Retain a separate player verdict. Keep the card timer active for armed background attempts until they settle. Rebuild the background index for added categories and rearm open attempts on resume. SellThat plan authoring belongs to its own project.
