## Why
The Forever census lists LearnPvpTalents but the simulator discarded its arguments. A historical addon passes talent IDs in tier order (#969).

## What Changes
Capture valid requests in the existing legacy talent fixture and classify the provider as request-only.

## Impact
Authors can assert the intended batch. The trace cannot establish acceptance, selection or a current response.
