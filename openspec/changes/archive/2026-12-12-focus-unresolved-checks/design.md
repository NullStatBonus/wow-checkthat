## Context
Filtering a compiled plan changes the checksum and disconnects evidence. Captures may depend on earlier categories.
## Goals / Non-Goals
Reuse category selection and the full import. Preserve matching evidence. Separate player decisions from automatic checks. Client measurement extensions remain under #494.
## Decisions
Bind each generated command to the client, addon, loaded version and imported plan checksum. Include whole setup categories and transitive capture providers. Keep start explicit and reject an existing open run. Replay selected categories before writing the handoff.
## Risks / Trade-offs
Plan authors must declare dependencies. Only capture references establish cross-category order. The source plan still contains the instructions for each action. Client layout still needs player judgment.
