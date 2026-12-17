## Decisions
The watch command is the only caller that requests startup diagnostics. A direct call retains the same two return values as an unsaved target change. The caller remains responsible for storing the scene.

## Non-Goals
No selection model change or inference about the conflicting friendly selections under #911.
