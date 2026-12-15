## Context
The request log proves arguments reached a provider. It cannot prove client acceptance or service results.

## Goals
Report the affected API names per client. Keep private arguments out of the confidence report.

## Decisions
Use onChosen only at the recording site. Tail-call shared recorders to preserve the caller distinction in H.recordEmptyCalls. Exercise the actual CLI gate with an addon and a test-only control.

## Risks
A previously green HIGH gate can now report PARTIAL. Scenario assertions and request return values stay unchanged.

## Non-Goals
Service simulation and live acceptance remain separate evidence work under #494.
