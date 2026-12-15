## Decisions
Keep the original assertion location and compare the escaping error with the recorded diagnostic for this hook. Attach the label to the scenario only when it appears in the scenario requirements. Keep raw errors and undeclared labels out of the public report.

## Non-Goals
Assertion matching semantics remain compatible. Source filenames in expected error matching are tracked in #891.
