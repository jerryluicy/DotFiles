---
name: jerry-skill-editing
description: Rules Jerry applies when creating, writing, editing or reviewing an agent skill (SKILL.md or a skill's references/). Use when the user asks to create a skill or change one. Check the draft against every rule below before reporting done. Also invoke by name.
---

# Jerry Skill Editing

The edited section must come out shorter.

1. **No examples naming real code** — they go stale. Teach generically (`(A and B) or C`).
2. **Say each rule once** — if another section has it, cite it (`§Step 9a`).
3. **One word per concept** — analyzer events: **gate** for the condition, **part** for each piece.
4. **Never name a specific insight/event** — they get changed or deleted. Say "the event", not its key.

## Creating a skill: check the draft against these

**Need**
- A skill is worth its tokens only for steps an agent cannot derive from the code, the docs it already loads, or its own training. A fact every agent needs goes in the project's agent guide. A command goes in a script or build target.
- If another skill already covers the topic, link to it.
- One job per skill. If the description needs "and" to join two jobs, make two skills.

**Name and description**
- Name: lowercase letters, digits, hyphens, at most 64 characters, equal to the directory. Say the activity; avoid `helper`, `utils`, `tools`.
- Description: third person; what it does and when to use it. At most 1024 characters, no angle brackets, no lists of modules or paths. It is the only text loaded before the skill triggers.
- Test it with a few prompts that should select the skill and a few near-misses that should not.

**Body**
- Under 500 lines. Detail needed only sometimes goes in `references/`, linked from `SKILL.md` with when to read it.
- Add only what the agent lacks. Ask of each paragraph: does it earn its tokens.
- Exact commands for fragile steps; a goal and criteria for judgement.
- Explain why a rule matters. Keep capitals and "never" for rules that break things.
- State a command sequence once. Fold an exception into its rule.
- When unsure, ask; no default that acts on a guess.
- No report or changelog steps: the PR and git history carry that.

**References**
- Link every reference from `SKILL.md`, one level deep. A reference over 100 lines opens with a contents list.
- Do not copy what another doc owns: link it. No hand-kept inventories or counts.
- Point only at files, skills and commands that exist.

**Scripts**
- A deterministic or long (about 25 lines) procedure goes in `scripts/`; tell the agent to run it.
- A script gives explicit errors that say what to do, and documents its exit codes. A "read-only" step must not write.
- Test scripts: common case, corners, and a control that must report nothing. Write the expected output first.

**Staleness and people**
- No PR or issue numbers, commit hashes, dates, line numbers, version pins, or "as of today". Describe how to look the fact up.
- Never name a person, team or handle. Read ownership at run time.

**Validate**
- Run the skill on at least three real cases and say what was not tested.


In mirrored repos run `make sync-ai-skills`.
