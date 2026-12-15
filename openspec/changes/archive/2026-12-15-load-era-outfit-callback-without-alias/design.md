## Context
The stock hash import retains the callback separately from alias registration.

## Goals
Exercise the original outfit parser with existing transmog state and leave unobserved aliases absent.

## Decisions
Limit the exception to the Era outfit key. Preserve the source ownership and registration checks.

## Risks
A callable function cannot establish live transmog support.

## Non-Goals
The Era voice callback lacks localized command strings and remains under #547.
