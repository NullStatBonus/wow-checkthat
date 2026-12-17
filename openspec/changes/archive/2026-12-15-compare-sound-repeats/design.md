## Context
Earlier observations do not distinguish duplicate suppression from channel choice.

## Goals
Retain the original readings. Compare first and immediate repeat calls for each channel independently.

## Decisions
Use the asynchronous idle reader. Omit the channel argument for the default pair. Space pairs by two seconds and retain the actual elapsed time. Stop delayed playback on combat or timeout. Store handle types only.

## Risks
Other UI sounds may overlap. The probe cannot establish audibility.

## Non-Goals
Do not change the sound model or grant C8 credit before independent client observations (#882).
