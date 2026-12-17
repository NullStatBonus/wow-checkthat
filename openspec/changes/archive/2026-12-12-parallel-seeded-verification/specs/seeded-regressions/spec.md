## ADDED Requirements

### Requirement: Bound parallel seeded runs
The verifier SHALL isolate each seeded edit in its own copy, bound the total number of simultaneous client processes by the worker limit, and assign results to the requested client in a stable order.

#### Scenario: Overlapping mutations
- **WHEN** three workers execute cases on both clients
- **THEN** each process sees only the intended fault and the output retains the serial case order

#### Scenario: Misdirected result
- **WHEN** the expected failure is reported for a different client
- **THEN** the intended client has no detection for that case
