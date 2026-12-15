## Context
Pinned service declarations provide callback shapes. Live timing remains unknown.

## Goals
Publish the new data before listeners read it. Distinguish service changes from request replies.

## Decisions
Compare identities inside their parent records. Keep the server connection separate from Battle.net. Require explicit club removal reasons and block failures. Preserve existing guild request behavior and exercise it on both clients.

## Risks
A missing record does not explain why it disappeared. Suppress removal messages without a configured reason. A finder status callback does not establish that the feature is available in the live build.

## Non-Goals
Calibration remains in #494. Remaining catalog triage stays in #877.
