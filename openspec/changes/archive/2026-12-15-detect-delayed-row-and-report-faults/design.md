# Design

Bind each icon request to a row revision and schedule the old response last. Coalesce updates by active run until the callback runs. Inject two events before advancing time and another after delivery. Require the named checks and three injected events.

## Non-Goals
This fixture does not establish native timing or require every addon to coalesce reports. Live measurements stay under #494.
