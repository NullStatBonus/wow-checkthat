## Context
The pinned client declarations supply payloads. Loaded consumers distinguish service data from menu or display changes.

## Goals
Keep callbacks tied to the underlying operation and client. Preserve explicit false and zero values.

## Decisions
Compare stable identities for camera, quest and language changes. Report a removed mail index after success. Treat a queued utterance and a pending challenge as separate lifecycles. Replaying the same expired snapshot cannot extend its deadline.

## Risks
Native scheduling is unknown. Use the harness clock and explicit playback outcomes. Never produce audio or send service requests outside the harness.

## Non-Goals
Live calibration remains in #494. Additional catalog review stays in #877.
