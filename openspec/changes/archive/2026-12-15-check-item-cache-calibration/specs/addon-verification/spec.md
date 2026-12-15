## ADDED Requirements

### Requirement: Failed item cache calibration
Verification SHALL require the client-specific I4 lookup results, request arity and ordered pair of failed item events with matching timestamps.

#### Scenario: Reversed callbacks
- **WHEN** GET_ITEM_INFO_RECEIVED precedes ITEM_DATA_LOAD_RESULT in the failed item reading
- **THEN** the verifier reports a mismatch and withholds verification
