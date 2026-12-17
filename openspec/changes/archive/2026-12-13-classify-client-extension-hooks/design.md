## Context
The two client builds share some parent hooks and override others.

## Goals / Non-Goals
Track verified empty callbacks separately from behavior. Further API calibration stays under #547, #741 and #750.

## Decisions
Use the source loader's function identity and the packaged parent's explicit hook marker. Store hooks in their own list. Check the runtime body before observing a call. Preserve client wrappers, return arity and overrides.

## Risks / Trade-offs
LuaJIT bytecode identifies empty functions only. Unsupported bodies remain outside automatic hook recognition. Regenerate lists when a client build changes.
