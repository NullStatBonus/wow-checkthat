## Context
Collection preserves the first revision and writes a collision to the existing problems log. Imports previously returned an error without retaining the collision. An invalid refusal index previously appeared empty.

## Goals / Non-Goals
Prevent release credit from conflicted or unreadable evidence. Keep ordinary drift scoring and the original stored revision. No new player activity is required to review evidence.

## Decisions
Read distinct run and revision pairs from the existing collection warning format. Keep conflict counts separate from unreadable revisions. A dedicated release folder with a logged conflict needs review even when its original result looks valid. Expose counts only in the combined report. Prepare the refusal index in the destination folder before replacing it.

## Risks / Trade-offs
A conflict in a shared folder blocks the whole live gate. Preserve the original sources and isolate the reviewed copies in a new folder. The tool cannot recover earlier rejected imports that left no record.
