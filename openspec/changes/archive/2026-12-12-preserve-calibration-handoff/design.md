## Context

The release report compares runs with the simulator build. The guide already compares open attempts with the observed probe build.

## Goals / Non-Goals

Reuse finished evidence for handoff advice. Keep the release criteria unchanged. Live build alignment remains under #494.

## Decisions

Use the existing strict drift comparison for the probe build. Exclude disputed steps from deferral. Prefer a finished match to an open duplicate. Add pendingCalibration in report format 5.

## Risks / Trade-offs

The observed build may differ from the current installation. Always require the normal release comparison after calibration. A focused category can still need a deferred step for setup.
