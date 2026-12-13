## Context
#509 covers four bursts of execution warnings at load. #510 covers the final row. #511 covers button callbacks.
## Goals / Non-Goals
Use the reported offset and preserve the visual verdict. Keep the previous error handler working. The trigger of the warnings needs a live retest under #509. Category handoff remains under #496.
## Decisions
Do not install the handler during idle initialization. Stop recursion through the same wrapper and release it only while still current. Keep a bounded diagnostic for the execution warning. Preserve both the recorded and nominal offsets. Separate the measured callback sequence from physical clicks.
## Risks / Trade-offs
A numeric position cannot prove visibility. A repeat run must exercise the installed game and verify restarts. No raw player files enter Git.

The LUA_WARNING listener adds one event at idle and during runs (9 to 10). It catches warnings before a run starts. The two-session budget test measured unchanged frame and OnUpdate counts.
