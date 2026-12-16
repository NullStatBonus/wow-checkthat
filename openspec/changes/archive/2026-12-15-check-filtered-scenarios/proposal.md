## Why
A name filter could select one passing test and hide a duplicate registration for the same client.

## What Changes
Account for filtered registrations when checking required scenarios. Keep separate client implementations valid.

## Impact
Only the opt-in scenario gate changes. Public text, JSON and JUnit retain their existing duplicate diagnostics.
