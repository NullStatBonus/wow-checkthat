# Require named UI providers
## Why
A partial load can install thousands of helpers and miss the one the addon needs (#848).
## What Changes
Add repeatable --ui-helper to test and offline.
## Impact
Opt-in runner checks and author guidance only.
