# Verify fresh widget reads

## Why
A fresh window lookup produced a fabricated frame. Several invalid widget calls returned normal values.

## What Changes
Compare boolean and error outcomes and window references across both full archives. Correct missing arguments, line anchors and HTML text styles.

## Impact
Level 9 harness and replay. No new client calls.
