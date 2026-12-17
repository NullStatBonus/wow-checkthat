## Why
The Forever aura group source requires an immediate error for secret map keys. A retained-key audit misses reads and temporary writes.

## What Changes
Guard the fresh frame maps created by the stock aura group file and keep the existing audit for raw writes.

## Impact
Level 9 with the Forever source pin detects errors during normal aura frame lookup and assignment.
