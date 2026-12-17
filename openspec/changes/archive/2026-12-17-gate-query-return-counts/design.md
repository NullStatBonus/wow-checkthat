## Decisions
Use the shipped CTProbe value file only for test expectations. Restore the fixture that disables measured answers before starting the runner. Keep read-only calls in one session per client. Ignore GUID aliases because they are not literal arguments. Require current samples for every selected function and retain minimum counts for each build.

## Non-Goals
This comparison makes no claim about matching character state or values. It does not add credit to measured-gap groups or run calls in the live client (#937).
