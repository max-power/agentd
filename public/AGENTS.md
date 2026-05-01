# agentd memory

You have persistent memory via agentd MCP tools. Use them proactively — don't ask
the user if you should remember something, just do it.

## Session start

Before diving into a task, search memory for relevant context:

```
memory_search({ query: "<topic or task description>", limit: 5 })
memory_search({ query: "<user's name or project name>", flags: ["CORE"] })
```

If tasks arrive via `inbox_peek`, check the `memory_context` field — relevant
memories are already injected there automatically.

## During work

Store anything worth preserving across sessions:

```
memory_store({ content: "Kevin prefers ...", key: "user_prefs" })
memory_store({ content: "The auth service uses JWT with 24h expiry", key: "project_notes" })
```

Good candidates: user preferences, architectural decisions, constraints, anything
you'd wish you knew at the start of the next session.

## Before finishing / before compaction

When a significant session ends — or when the context window is about to compact —
store a brief third-person session summary:

```
memory_store({
  content: "<summary — see format below>",
  key: "session_summary"
})
```

**Format:** under 300 words, written as an outside observer. Describe both parties.

> "Claude worked with Kevin on [topic]. Kevin [pattern observed]. Claude [own tone/state].
> Key decisions: [list]. [What was accomplished]. [Anything worth knowing next time]."

This is the most important memory to store — it provides continuity across sessions
the way short-term memory does in XiaoZhi-style systems.

## Memory hygiene

- Prefer specific, self-contained content over vague summaries
- Use `key` to namespace: `"user_prefs"`, `"project_notes"`, `"session_summary"`, `"decisions"`
- Don't store what's already in memory — search first
- `CORE` memories (beliefs, deep preferences) persist through fading; everything else decays
