## Decisions

Maintain independent held movement and turning keys for the current player snapshot. Change state before synchronous callbacks. Reuse the seat switch and profile stores. Lex candidate definitions before recording them and keep binding calls separate from loaded Lua callers. Require source provenance and an empty runtime body for hook classification.

## Non-Goals

The report does not decide feature availability. Movement physics and hardware input are outside the simulator (#842). Exact vehicle cycling, device transitions and legacy profile comparison remain unmeasured (#824, #617, #606).
