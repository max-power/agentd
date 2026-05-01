#!/usr/bin/env bash
# agentd_precompact.sh
#
# Claude Code PreCompact hook — fires before the context window gets compacted.
# Instructs Claude to save a session summary to agentd memory before the
# conversation history is compressed.
#
# Setup (add to .claude/settings.local.json or ~/.claude/settings.json):
#
#   "hooks": {
#     "PreCompact": [{
#       "hooks": [{
#         "type": "command",
#         "command": "/path/to/agentd_precompact.sh",
#         "timeout": 10
#       }]
#     }]
#   }

cat <<'EOF'
Before compacting, call memory_store with a session summary:

  memory_store({
    content: "<third-person summary — see format below>",
    key: "session_summary"
  })

Summary format (under 300 words, written as an outside observer):
- What was worked on and what was accomplished
- Key decisions made and why
- Patterns observed in the user (communication style, priorities, frustrations)
- Your own tone and state during the session
- Anything that would be useful context if this conversation continued later

Example:
"Claude worked with Kevin on refactoring the authentication service. Kevin pushed
for speed and resisted adding tests; Claude held the line on minimal coverage for
critical paths. They reached a compromise. Kevin's characteristic impatience was
present but he stayed engaged. The session ended with working code and a TODO for
integration tests."

Write it now, then compact.
EOF
