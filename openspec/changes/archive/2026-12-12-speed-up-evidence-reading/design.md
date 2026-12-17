## Context

The parser visited every ordinary byte in Python and the encoder repeated this for every string.

## Goals / Non-Goals

Reduce elapsed time on real probe evidence while keeping byte-for-byte compatibility. Continue parsing the entire file without executing Lua.

## Decisions

Search for the matching quote, backslash or line break and keep the existing escape parser. Use standard JSON encoding for decoded strings. Invalid UTF-8 requires one replacement character per bad byte so decode with surrogateescape on failure and replace each escaped byte separately.

## Risks / Trade-offs

A standard replacement decoder merged truncated sequences. Compare long mixed strings, malformed escapes, Lua reference fixtures and real captures in both orders.
