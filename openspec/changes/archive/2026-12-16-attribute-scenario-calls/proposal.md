## Why

Client totals cannot identify which of several scenarios depended on a default, mock or measurement (#492).

## What Changes

Collect per-test evidence for named scenarios during required checks. Include attribution in text, JSON, JUnit and author verification. Check consistency in the candidate gate (#567).

## Impact

Existing client totals and assertion verdicts remain unchanged. Scenario detail is optional. No player steps or addon changes.
