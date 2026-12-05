---
name: jerry-context-export
description: Exports where the current ticket stands as a very short, human-readable Markdown brief - ticket link, summary, drift from the ticket, decisions so far, and planned behaviour and technical changes - with just enough for an AI agent to pick the ticket up. Use when the user asks to export context, hand off the work, sum up where a ticket stands, or list the decisions so far. Also invoke by name.
---

# Jerry Context Export

A person reads this brief. It must fit on one screen: at most 25 lines, one line per bullet, at most 5 bullets per section. Cut detail before you break the limit; an agent can read the code and the ticket for the rest.

- Print rendered Markdown in the chat, never in a code block. Write a `.md` file only when asked.
- Take the ticket from the chat or the branch name. Fetch its title with `gh`.
- Drift: only where our work differs from the ticket, and why.
- Mark unverified facts `(unverified)`. Never include secrets.
- Omit empty sections.

## Template

```markdown
# <ticket number and title> - context
[#N title](url) · branch `name` · PR [#M title](url) · plan `path`

**Summary:** <1-2 sentences: goal and where it stands.>

**Drift from the ticket**
- <Ticket says X; we do Y, because Z.>

**Decisions**
- <Decision - short reason.>

**Planned changes**
- Behaviour: <what a user or caller sees>
- Technical: <code, schema, endpoint or config> (done | planned)

**Open items**
- <Pending decision or unverified fact.>
```
