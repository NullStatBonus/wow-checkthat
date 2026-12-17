## Decisions
Give the generated glue-screen query the existing false runtime default in both source passes. Keep provided answers intact. Load the Forever model file with the character provider. Route normal updates to Blizzard and keep the existing pan calculation for character changes after load.

Retain the captured registrar list. Suppress only bootstrap registration during settings file loading. Fresh registrars must still register their own callbacks. Keep the empty in-game addon dialog hook out of substantive coverage.

## Non-Goals
No login-screen simulation, new character model or narration startup. Narration remains deferred under #761. Track the source correction under #775 and inventory work under #547.
