## Why
A test that saves an addon function before calling it can lose the evidence behind its answer when LuaJIT removes a tail call. That allowed HIGH confidence for unmodeled queries (#965).

## What Changes
Resolve named locals and captured variables from the calling test. Attribute calls only to functions originating in addon code.

## Impact
Level 9 call attribution, confidence and measurement checks. No change to API return values.
