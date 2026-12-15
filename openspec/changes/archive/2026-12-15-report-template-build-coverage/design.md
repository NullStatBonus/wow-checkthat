## Decisions
Use the census as the reference. Validate recorded return positions and values with the importer. Count zero returns and omit empty template maps. An API with any stale or unattributed combination cannot count as fully current. Check integer counts and the exact field set before using the summary.

## Non-Goals
Inventory freshness is not scenario fidelity. Do not promote unmatched legacy answers or publish player values (#494).
