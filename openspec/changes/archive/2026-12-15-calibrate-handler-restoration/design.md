## Context
H10 records one Era session and two Forever sessions.

## Goals
Detect differences in protected call handling and handler restoration for #494.

## Decisions
Compare both protected calls, setter results, invalid input and restoration. Ignore the source file and line in the raised message because the test and probe use different files.

## Risks
The test checks runtime behavior after setup.

## Non-Goals
This replay does not establish early addon load order.
