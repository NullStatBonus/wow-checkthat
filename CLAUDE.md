@AGENTS.md

## Claude Code

Do small or tightly coupled work inline. Delegate a bounded search, research question, independent edit, or review when it saves substantial context or time.

Use Haiku for lookups and Sonnet for routine implementation. Reserve Opus or the inherited model for difficult design or debugging questions that remain unresolved. Name the model in every delegation. A subagent with no named model inherits the session's model.

Delegate to the `reviewer` agent to check a change against its specs before archive. Delegate to the `verifier` agent to run `make verify` once the change is archived (so `build/verify.json` matches the tree to commit, push, or tag); it reports and never fixes. Neither can edit files; act on their reports in the main session.

When delegating UI work, ask the subagent to check Blizzard UI source and popular addons for an established control.
