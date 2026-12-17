# Design
Reject the sentinel after normalizing each writer. Check integer types before comparing counts because boolean and floating values compare equal to integers in Python.
## Non-Goals
Keep private diagnostic reports and historical version comparisons compatible. File-level provenance remains outside the export format (#567).
