# Design
Reuse measured-call tracking and the verifier's build attribution check. The optional gate accepts current exact and derived answers. Preserve the existing confidence threshold semantics. Look through recognized model and Blizzard helper frames only when addon code remains visible. Never attribute direct test reads through this path. Use format 7 for the additive measuredCalls map.

For the recorded C8 sequence retain the simulator return shape and flag it as a chosen default. Check the first handle and frame so a stopped sound or a later frame does not trigger the warning.

## Non-Goals
LuaJIT can erase tail callers, and counters cover only attributed template reads (#890). The cause of the sound mismatch remains open (#882).
