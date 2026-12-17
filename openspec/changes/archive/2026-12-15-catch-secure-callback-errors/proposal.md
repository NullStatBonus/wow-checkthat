## Why

A custom handler can consume a failed secure callback. Verification then accepts a broken background task (#903).

## What Changes

Check existing secure call failures across every load during forced verification.
