## ADDED Requirements

### Requirement: Historical regression isolation
Format 2 gap observations SHALL retain an explicit build. A historical replay SHALL NOT supply a current calibration log entry or populate the normal item or trait caches.

#### Scenario: Historical measurements in an offline toolkit
- **WHEN** the checkout and packaged pilot agree on a mixed gap bundle and the other build inputs match
- **THEN** offline regression results may pass only with false alignment and no live claim

#### Scenario: Incomplete observation metadata
- **WHEN** a format 2 source build is missing
- **THEN** verification and merge reject the bundle without inferring the latest build
