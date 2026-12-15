## Why
The C8 sound kit reading changes the channel and repeats a kit at the same time. Both clients disagree with the simulator on that call.

## What Changes
Include delayed same-channel pairs in the existing C8 reader and preserve boolean false in playback results.

## Impact
The next grouped collection may play additional checkbox sounds. No separate step is required.
