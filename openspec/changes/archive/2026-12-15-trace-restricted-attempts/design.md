## Context
Both clients document the calls as restricted. Neither capture demonstrates authorization or resulting state.

## Goals
Detect unwanted attempts and verify their order across changes in combat state.

## Decisions
Use a resettable ctx.state area. Preserve default diagnostics when disabled or called with arguments. Share the existing request-only confidence rule.

## Risks
A recorded call does not show that the client would permit the action. An empty trace covers only documented arity.

## Non-Goals
Live behavior calibration remains under #494. No target selection, connection changes or simulated permission checks.
