---
name: jerry-reverse-engineer-pr
description: Reconstructs the pull request that a set of code changes implies (title, summary, change list) from the diff alone, without reading commit messages, PR or issue text, or the branch name, then lists where the code is unreasonable or does not support that story. Use when the user asks to reverse engineer a PR, guess the intent of a branch, or blind-check whether local changes make sense on their own. Also invoke by name.
---

# Jerry Reverse Engineer PR

This is a blind test. If a reviewer can rebuild the intent from the code alone, the code tells its own story. Anything outside the code leaks the author's intent and spoils the test.

## Blind rules

- Do not read commit messages, `git log` output, PR or issue text, and do not run `gh`.
- Do not use the branch name, a ticket number in it, or a link in a code comment as evidence of intent. Comments are code: read them, but do not open their links.
- If you saw something outside the code by accident, say so in the reply.

## Steps

1. Pick the base: the one the user names, else `main`. Diff from the merge base: `git diff <base>...HEAD --stat`. If `git status` shows uncommitted changes, ask whether they belong to the change before you include them.
2. Read production code first, for example `git diff <base>...HEAD -- '*/src/main/*'` (adapt the path to the repo layout). Read new files whole. When the output is large, read it in chunks; do not skip parts.
3. Find the core idea: the new type or pattern that most changed files depend on. Read it before the files that use it.
4. For each removed or renamed public method, endpoint or class, search the whole repo for callers, from the repo root. Callers in other repos cannot be seen; say so.
5. For each new public method or endpoint, check whether anything calls it yet.
6. Read tests last. They show what the author meant to guarantee; compare that with what the production code does.

## Reply

Keep it concise. Two sections:

**Reconstructed PR**: a title, a 2 to 3 sentence summary of why the change exists, and a list of changes grouped by concern, not by file.

**Is it reasonable?**: a one-sentence verdict, then numbered findings, most severe first. Each finding names the file and symbol, says what is wrong, and why it matters. Look for:

- changes that do not fit the reconstructed intent (scope creep, unrelated removals)
- a behavior change hidden inside a refactor
- the old and new code paths treating input differently (validation, sanitizing, logging, metric labels)
- production code shaped around tests or mocks
- logic duplicated next to an existing helper
- new public API that nothing calls yet

End with what you did not run (build, tests).

For a severity-ranked review of a published PR, use [jerry-pr-review](../jerry-pr-review/SKILL.md) instead.
