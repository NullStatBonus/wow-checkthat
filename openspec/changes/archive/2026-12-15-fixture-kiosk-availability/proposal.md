## Why
Both login screens branch on the first kiosk login result. The simulator lacked a way to exercise that branch safely.

## What Changes
Add a boolean availability flag within the existing kiosk session fixture. Use fixed placeholder strings when enabled.

## Impact
Level 9 tests can check presence or absence on either client. The result remains synthetic.
