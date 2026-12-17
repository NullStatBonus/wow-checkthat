## Context
The combined verifier disables optional source trees. The second command runs a standalone test that fills unset variables from configuration files.

## Goals / Non-Goals
Keep both packaged checks reproducible. Preserve optional sources for normal development.

## Decisions
Set both client variables to empty strings in a child environment. Removing the variables would let the settings reader fill them again.

## Risks / Trade-offs
The archive check exercises only the bundled simulator. Run source-backed controls separately to check the optional model.
