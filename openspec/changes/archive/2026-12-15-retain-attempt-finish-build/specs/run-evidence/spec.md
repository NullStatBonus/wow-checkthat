## ADDED Requirements

### Requirement: Attribute verdicts across client updates
A completed attempt SHALL keep its opening build and record an optional finishedBuild when the client build at the verdict differs. Drift and numeric fact extraction SHALL require both recorded endpoints to match the reference build.

#### Scenario: Open step crosses a patch
- **WHEN** a verdict is recorded on a different client build from the attempt start
- **THEN** reports show both builds and neither build alone receives verification credit

#### Scenario: Completed steps before a patch
- **WHEN** the player ends the run after a client update
- **THEN** all previously completed attempts keep their original build evidence

#### Scenario: Legacy attempt
- **WHEN** the finish build is absent
- **THEN** readers keep the existing attempt build comparison with the run build as fallback
