## Why
A fault that produces the expected assertion through a defaulted call can earn detection credit. A clean run can use an approximate answer and still report HIGH (#963).

## What Changes
Apply the pilot scenario evidence checks to the working and faulty copies of every seeded case. Preserve separate reasons for bad controls and unsupported failures.

## Impact
Seeded verification and the packaged pilot share the same trace validation. Ordinary addon tests retain their existing confidence rules.
