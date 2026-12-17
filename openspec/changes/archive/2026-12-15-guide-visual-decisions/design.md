## Context
The verifier already selects cards and scenarios. The compiled plan carries player-facing instructions.

## Goals
Make the remaining player decisions reviewable before opening the game.

## Decisions
Use the selected plan fields only. Show each expected result separately. Omit optional diagnostics and the initial preamble on resume.

## Risks
An assertion label describes an intended check. It cannot prove the player saw the expected result.

## Non-Goals
No changes to game input, verdict semantics or evidence formats (#496).
