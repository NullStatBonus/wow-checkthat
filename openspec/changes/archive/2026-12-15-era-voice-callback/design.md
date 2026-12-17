## Context
The Era census includes the public callback. Shared SlashCommands supplies the parser. CTProbe confirms voice access without confirming a slash command.

## Goals
Exercise stock help and leave behavior without adding a command or copying the parser.

## Decisions
Validate both fields before replacing the voice snapshot. Read the current fixture on each direct call and report chosen inputs. Use the previous stub when strings are absent.

## Risks
Fixture strings are synthetic. No live alias or localization is inferred.

## Non-Goals
Live calibration remains in #494. Other loader gaps remain in #753.
