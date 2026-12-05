---
name: jerry-check-pr-review
description: Triages PR review comments written by another developer and judges whether each one is reasonable, what it asks, how to fix it, and roughly how many lines the fix changes. Read-only — it never applies the fix. Use when the user pastes review feedback, a reviewer's comments, or a PR review URL and asks whether the points are fair, valid, or worth acting on. Also invoke by name.
---

Judge each point of someone else's PR review. **Read-only:** no edits, commits, or PR replies.

For a PR URL, pull `gh pr view <url> --json reviews,comments` and `gh api repos/<owner>/<repo>/pulls/<N>/comments`. Read the code each comment points at before judging.

**Verdicts** (one per item; for any but the first, add a clause saying why):
- **Reasonable** — act on it in this PR
- **Out of scope** — valid, but a follow-up
- **Partly reasonable** — real concern, wrong or overreaching remedy
- **Not reasonable** — misread, already handled, or contradicted by spec/behavior

**Tags** — one bracket right after the verdict, tags joined by ` / `; omit it when none apply:
- `PRE-EXISTING` — the code the comment points at is not added or changed by the PR (check the PR diff)
- `TEST-ONLY` — the fix changes only test code, no production code

**Format** — reviewer's order, merge near-duplicates (say so):

```
**1. <short title>** — <Verdict> [PRE-EXISTING / TEST-ONLY] · ~<N> lines
Asks: <1 sentence, business behavior where possible>
Fix: <1 sentence, prose naming the file/function; no code>
```

If a comment is too vague to judge, name the one thing you need from the reviewer.
