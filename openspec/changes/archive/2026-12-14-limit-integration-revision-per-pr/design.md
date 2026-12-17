## Context
The current main branch uses doc 8. The toolkit compares each addon's stamp with the integration contract.
## Goals
Use one revision for all integration rule changes in the same PR or release.
## Decisions
Read the base and staged revisions from the same trees as the other gates. Require a single positive revision in each. Reject decreases and jumps. Check upgrade rows for duplicates and gaps.
## Risks
An addon stamped from a development checkpoint above doc 9 will not receive the normal stale stamp warning. Recheck it against the final contract before writing a new stamp.
## Non-Goals
Changes to other repositories and published contract history.
