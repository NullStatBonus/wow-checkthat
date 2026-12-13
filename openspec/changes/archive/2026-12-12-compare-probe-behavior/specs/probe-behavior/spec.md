## Purpose
Compare widget behavior against a real measurement of the same build.

## ADDED Requirements

### Requirement: Preserve and reconcile observations
The development probe SHALL retain the original client build with observations across reload. The CLI SHALL compare click order, final anchor edit callbacks and inserted text against the offline probe.

#### Scenario: Client update
- **WHEN** a player reloads on a newer client
- **THEN** the original reading retains its build and cannot verify a different offline build

#### Scenario: Divergence
- **WHEN** the offline and recorded callback orders differ
- **THEN** the comparison identifies the affected field and fails

#### Scenario: Broken reading
- **WHEN** the probe lacks provenance or a required call fails
- **THEN** the comparison cannot report agreement
