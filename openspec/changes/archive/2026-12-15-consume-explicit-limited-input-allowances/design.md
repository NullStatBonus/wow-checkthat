## Context
Both pins document limited input. No live calls were sampled.

## Goals
Expose repeated attempts using the supplied allowance map.

## Decisions
Use the existing blocked action log. Require both click allowances before spending either.

## Risks
Partial denial behavior is a harness assumption.

## Non-Goals
Hardware timing and focus eligibility remain unresolved under #547. Never dispatch input.
