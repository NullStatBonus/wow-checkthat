## Decisions

- **Opt-in, not a stricter default.** `ct lines` is a stable command ([tools guide](../../../docs/tools-guide.md)): its output only gains lines, and CI runs `ct lines --strict` on existing plans. The ordered check can miss a line the addon does write, for example a message built across several source lines, or from a value kept in another file (an enum table, a shared logger). Making it the default would turn such a found line into a `--strict` failure with no change to the plan or the addon. So without `--all-runs`, every existing plan keeps its found and not-found lists, its summary line and its exit code. The only new output is a `partly found` line, which is an addition. With `--all-runs`, a partly found pattern moves into the not-found list, as #344 asks. A plan whose patterns have one literal run gives the same result with or without the flag.
- **The old rule first.** A pattern is found only when its longest run is found by the old rules (whole text, format string, tag, word runs). The ordered check can then only lower the result, never raise it, so `--all-runs` finds a subset of what the default finds.
- **One source line.** The unit is one line of one file, tried as plain text and, when it holds a format conversion, as format tokens. A run may cross a conversion when at least one character and half the run are the line's own text or a value quoted in the same file (the #342 rule). A run inside a conversion alone proves nothing, so `("items: vendor %s")` does not hold `-> flagged`.
- **No alternation expansion.** #344 proposed expanding `(cancel|allow)` into one line for each choice. Lua 5.1 patterns, which CheckThat matches with `Pattern.Find`, have no alternation: `^popup: (cancel|allow)$` matches only the text `popup: cancel|allow`, in the game as here. Expanding it would report as found a line the game never matches. `ct lines` keeps reporting it as not found, and now prints why.

## Non-Goals

- A unit wider than one source line (a call split over lines, a value from another file).
- A `ct validate` warning for `(a|b)` in a pattern: `ct lines` gives the hint where the miss shows.
