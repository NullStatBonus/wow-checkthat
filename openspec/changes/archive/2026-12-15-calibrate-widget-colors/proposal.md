# Calibrate widget colors

## Why
The level 9 client kept fractional channels and created a fill texture on read. Both conflict with archived W23 samples.

## What Changes
Round channels, share region alpha, respect absent fill textures and verify seven more setter transitions per client.

## Impact
Level 9 engine and offline tests on both clients.
