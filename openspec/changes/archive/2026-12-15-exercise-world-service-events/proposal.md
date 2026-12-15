## Why
Addons can miss state transitions during voice playback, gossip, travel and service use even when the corresponding getters work.

## What Changes
Model changes through existing state providers and test actual callback delivery, including stopped playback and expired challenges.

## Impact
Level 9 for both clients and the offline catalog listener.
