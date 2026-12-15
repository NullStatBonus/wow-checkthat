## Decisions
Remember the outermost visible client helper. When a test is the next file on the stack, check the helper's call name against the addon namespace and source. Exclude direct calls to a global table function of the same name. Keep unrelated files and runner setup outside addon counts.

## Non-Goals
No instrumentation of addon functions. Anonymous callbacks, aliases and deep stacks may still obscure the caller. No API or return changes.
