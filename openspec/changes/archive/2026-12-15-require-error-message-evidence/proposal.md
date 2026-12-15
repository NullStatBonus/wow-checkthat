## Why
A test named test_invalid.lua can accept any error when it expects the text "invalid". This gives required scenarios false credit on both clients (#891).

## What Changes
Check scenario evidence against the message without Lua file or string chunk locations and standard stack trace lines.

## Impact
Only the opt-in scenario check loses credit. Existing assertion results and return values remain compatible.
