@AGENTS.md

## Claude Code

- Plan mode: for Tier 3, and before any design decision with real tradeoffs, enter plan mode yourself if you can; otherwise ask the user to press Shift+Tab. With `/model opusplan`, planning runs on Opus and building on Sonnet.
- Review: use the `reviewer` subagent (fresh context, Opus). Give it the plan and the pull request diff, not your conclusions.
- Lookups: use the `docs` subagent for documentation lookups.
- Hooks in `.claude/settings.json`: the Stop hook runs the fast verify command; the PreToolUse guard blocks risky git and gh commands and checks the merge rules. A block is final: say what was blocked and ask.
