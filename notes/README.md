# Decisions

Keep one short Markdown file per decision that future contributors could not infer from the code.
Use a descriptive name such as `2026-12-18-search-index.md`. Link it from the related issue or
the project section of [AGENTS.md](../AGENTS.md) when it affects future work.

```markdown
# Decision title

Date and status (proposed, accepted or superseded)
- What constraint or measurement prompted the decision?
- Which option did we choose, and why?
- What cost did we accept? When should we reconsider?
- What test, source file or issue supports this? Which earlier decision does this replace?
```

Git carries reviewed decisions between machines. Use ordinary relative Markdown links. You can
open this directory as an Obsidian vault with restricted mode on and WikiLinks off. The local
vault settings stay ignored. Avoid syncing the checkout with two tools at once. Agents can read
the same files directly.

For task progress, see the [handoff procedure](../.agents/skills/continue-work/SKILL.md).
Do not store secrets, personal notes, production payloads or transcripts here.
