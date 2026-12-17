## Decisions

Observe calls from the test file. Keep addon code and its function identities intact. Use the actual function source to distinguish addon callbacks from direct API calls in setup. Preserve Lua result counts and error handling. Reuse that source when tracing a lost caller without recording arguments.

## Risks

LuaJIT can discard the caller and synthetic code can hide its origin. Exercise test-only lookalikes, nested callbacks, nil results and protected errors on both clients.

## Non-Goals

No inference of native contracts for #974. No gameplay or test execution in the live client.
