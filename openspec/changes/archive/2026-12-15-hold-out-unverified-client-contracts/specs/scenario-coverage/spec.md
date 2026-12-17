## ADDED Requirements

### Requirement: Fallback and injected event holdouts

The offline addon report SHALL preserve the names of unmodeled calls and defaults by client. Scenario matching SHALL distinguish an injected notification from a simulator trigger.

#### Scenario: Fallbacks in a passing addon test

- **WHEN** a passing test uses unresolved API answers
- **THEN** the client report identifies the fallback names and misses a HIGH confidence gate

#### Scenario: A listener receives only an injected event

- **WHEN** the same addon listener is tested against injected and simulator requirements
- **THEN** only the injected sequence is verified
