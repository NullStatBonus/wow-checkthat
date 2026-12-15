## Context
RestrictedExecution captures table functions and frame methods and changes the string metatable at startup.

## Goals
Preserve stock rejection errors and leave the host string metatable unchanged.

## Decisions
Load the file with private bindings, an unprivileged caller and no compiler. Install the three original functions together only when the matching registry is in use. Preserve the existing simulated snippet runner.

## Risks
These paths do not establish live execution or native taint. Partial source retains fallbacks.

## Non-Goals
No privileged closure execution or changes to combat permissions (#753, #547).
