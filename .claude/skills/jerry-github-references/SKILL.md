---
name: jerry-github-references
description: Formats every GitHub issue or PR reference with its title, not just the number, and links commits by other authors. Use whenever a reply, summary, plan, PR description, or comment mentions a GitHub issue, pull request or commit (e.g. "#6344", an issues/ or pull/ URL, a commit SHA, "the ticket", "the PR"). Also invoke by name.
---

# GitHub references

Never cite a GitHub issue or PR by number alone. Always pair the number with its title, as a link:

`[#<N> <title>](<issue or PR url>)`

## Rules

1. **Number + title + link.** Use the real title. Shorten a long title only by cutting the end, never by rewording it.
2. **Fetch the title if you don't have it.** `gh issue view <N> --repo <owner>/<repo> --json title --jq .title` (or `gh pr view`). Do not guess a title.
3. **Every mention counts.** Applies to chat replies, summaries, plans, PR descriptions, and review comments, including repeat mentions in the same message.
4. **Keyword lines are the number alone.** In a PR body, write `Relates to #<N>` with no title and no link.
5. **Prefer the PR number.** When a description points at other work (blocked by, stacked on, depends on), cite that work's PR. Cite the issue only when no PR exists yet. Rule 4's `Relates to` line still names the issue.
6. **Commits by someone else are links.** When a pushed commit was not authored by the user (`git log -1 --format=%an <sha>`), write `[<short sha> <subject>](https://github.com/<owner>/<repo>/commit/<sha>)`.
