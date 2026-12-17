## Why
A first-page aura search or a bag scan that stops at a hole can pass tests with one populated entry. The addon must display results beyond each boundary (#495, #961).

## What Changes
Add two independent defects and clean controls to the seeded suite. Require the expected simulator callbacks and label changes on both clients.

## Impact
The verification tools exercise 35 faults per client. No addon changes.
