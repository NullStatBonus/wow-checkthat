## Decisions
Count pending attempts by label before Lua can invoke metamethods. Only successful completion balances an attempt. Preserve the counts through nested calls and reloads without wrapping callbacks or changing their error locations.

## Non-Goals
This check cannot observe expressions that fail before an assertion is called. It does not judge the relevance of the expected value (#492).
