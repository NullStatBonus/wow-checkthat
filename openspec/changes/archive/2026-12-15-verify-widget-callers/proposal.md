# Verify widget creation sites and addon fallback reports

## Why
Fresh region creation lost caller locations. An idle regression test expected modeled actions to use fallback code.

## What Changes
Retain creation sites and verify source exclusions on both clients. Use the recorded frame scale to check inheritance. Exercise fallback reporting with modeled and synthetic calls from one addon chunk.

## Impact
Level 9 harness and verification only.
