## Context
The reset and rotate methods reference an absent base method. The XML binds load only on the parent control frame.

## Goals
Keep normal template creation working. Give addon callers the stock direct-call error without inventing a base implementation.

## Decisions
Expose the two original functions without the late error wrapper. Require the exact file, caller, missing base and matching isolated error. Keep the defaulted class. Packaged-only methods retain missing-dependency status.

## Risks
These failures describe the pinned files. They do not prove what happens in the live client. A different source, error or provider must not inherit this evidence.

## Non-Goals
Other widget gaps remain tracked in #643 and #547.
