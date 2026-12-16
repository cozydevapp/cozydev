# Recorded hooks

Each file is a hook's stdin as the agent sent it, recorded on 2026-12-16 from Claude Code 2.1.348 and codex-cli 0.178.0
in a scratch folder, and scrubbed by rule: every string is `"x"` unless it is an id (made anew in the same shape, the
same id the same in every file), a hook's or a tool's name, or one of an event's documented words; everything under
`tool_input` and `tool_response`, and every key ending in `_path`, is `"x"` whatever it held.

`turn-permission.jsonl` and `turn-failed.jsonl` are one turn each, a line a hook, in the order the hooks ran, with `t`
the seconds from the turn's first hook.

One file was made, not recorded: `claude/StopFailure-rate_limit.json` is the recorded `StopFailure.json` with `error`
set to `rate_limit`, the word Claude Code's documentation gives for a turn stopped by the usage limit, since a turn at
the limit cannot be provoked.

`../codex-rollout.jsonl` holds the `token_count` lines and the turn markers of one Codex session's rollout, scrubbed the
same way; `../codex-rollout.name` is the name Codex gave its file. `../claude-agents.json` is `claude agents --json` while
one session waited at a permission prompt.
