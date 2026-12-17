## Decisions
Validate original code first. Use the existing Lua 5.1 scanner on normalized source to identify field and index assignments. The runner compiles the guarded form in memory and binds the current client when each cached chunk loads. The wrapper uses a fresh local name and preserves source lines. A frozen target receives a write error after its key and right-hand side evaluate. Missing keys with an existing __newindex handler can still delegate. Reads, length and iteration continue to use the original table.

## Risks
A guarded function can gain one upvalue and extra calls. Keep the original if the guarded version does not compile. Honor the level boundary and limit extra work to TOCs mentioning freeze.

## Non-Goals
This is not VM-wide enforcement. Dynamic scripts, hooks, XML, function declarations, other addons, assignments that freeze the receiver during evaluation and cross-addon ownership remain under #869. Keep table.freeze defaulted.

## Validation limits
Report the limits of frozen writes and secret key checks in test warnings and verification diagnostics. Retain strict failure for the dynamic hook stub. Static hook bans cover all 22 Era and 23 Forever declarations. Track the remaining limitations under #864, #869, #876 and #971. Revisit when addon code exposes a missed case, a client changes or safe evidence becomes available.
