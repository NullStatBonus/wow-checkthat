## Why
The wheel test checks a numeric index. It cannot establish whether an addon restores the matching viewport. The seeded suite also lacks a menu lifecycle fault (#495).

## What Changes
Add paired dropdown close and scroll restoration cases for each client.

## Impact
The seeded gate now requires 16 clean cases and 16 intended detections per client.
