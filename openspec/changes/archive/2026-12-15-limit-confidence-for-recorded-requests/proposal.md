## Why
A passing test that recorded an outbound request could still receive HIGH confidence without evidence of its effect.

## What Changes
Attribute recorded requests to addon code through the existing chosenDefaults report and limit confidence to PARTIAL. Preserve test setup isolation.

## Impact
Level 9 character providers, confidence gate tests and author guidance. No format changes.
