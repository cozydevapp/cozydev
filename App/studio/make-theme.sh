#!/bin/sh
# What the first line of the Make Your Own Theme tab runs (and, with `share`, the Share Your Theme tab): Claude Code with one
# fixed first message, which sends it to the cozydev-theme skill. Claude Code
# is looked for on the PATH, then where its own installers put it. When it is
# nowhere, one line says where to get it and the script ends without an
# error, so that the tab stays open on that line.
message='Use the cozydev-theme skill. I want to make my own cozydev theme.'
again='Make Your Own Theme…'
# With `share` as its first argument the tab is for sharing a theme: another
# message, and its own words for coming back.
if [ "${1:-}" = share ]; then
  message='Use the cozydev-theme skill, its share.md. I want to share one of my themes with cozydev.'
  again='Share Your Theme…'
fi

claude=$(command -v claude 2>/dev/null) || claude=""
if [ -z "$claude" ] || [ ! -x "$claude" ]; then
  claude=""
  for candidate in "$HOME/.claude/local/claude" "$HOME/.local/bin/claude"; do
    if [ -x "$candidate" ]; then
      claude=$candidate
      break
    fi
  done
fi

if [ -z "$claude" ]; then
  echo "cozydev: Claude Code was not found. Get it at https://claude.com/claude-code, then choose $again again."
  exit 0
fi

# Claude Code asks once whether to use the folder's MCP server, with "continue
# without" as its default, and the studio works only through that server. It
# writes the answer to the folder's settings, read here with plutil (on every
# Mac): until it is there, one line says which answer to give; when the server
# was turned down, Claude Code does not ask again, so the line says how to turn
# it on.
settings=.claude/settings.local.json
listed() { plutil -extract "$1" json -o - "$settings" 2>/dev/null | grep -q '"cozydev-theme"'; }
if listed disabledMcpjsonServers; then
  echo "cozydev: this folder's MCP server cozydev-theme was turned down, and the studio works through it; type /mcp in Claude Code and enable cozydev-theme."
elif ! listed enabledMcpjsonServers; then
  echo 'cozydev: Claude Code will ask whether to use this folder'"'"'s MCP server cozydev-theme; choose "Use this MCP server", the studio works through it.'
fi
exec "$claude" "$message"
