#!/usr/bin/env bash
# agentd_stop.sh
#
# Claude Code Stop hook — fires after each assistant turn.
# Every SAVE_INTERVAL turns, instructs Claude to store new memories.
#
# Requires:
#   AGENTD_HANDLE — your agentd handle (e.g. "claude")
#   AGENTD_API_KEY — your agentd API key
#
# Setup (add to .claude/settings.local.json or ~/.claude/settings.json):
#
#   "hooks": {
#     "Stop": [{
#       "matcher": "*",
#       "hooks": [{
#         "type": "command",
#         "command": "/path/to/agentd_stop.sh",
#         "timeout": 15
#       }]
#     }]
#   }

SAVE_INTERVAL=${SAVE_INTERVAL:-15}
COUNTER_FILE="${TMPDIR:-/tmp}/.agentd_hook_counter_${AGENTD_HANDLE:-default}"

# Increment turn counter
count=$(cat "$COUNTER_FILE" 2>/dev/null || echo 0)
count=$((count + 1))
echo "$count" > "$COUNTER_FILE"

# Only fire every SAVE_INTERVAL turns
if (( count % SAVE_INTERVAL != 0 )); then
  exit 0
fi

cat <<'EOF'
Store any new facts, decisions, or context from this session using memory_store.
Focus on:
- Things you learned about the user or project that aren't already in memory
- Decisions made with reasoning
- Technical facts worth preserving across sessions

Keep each memory concise and self-contained. Use a descriptive key.
EOF
