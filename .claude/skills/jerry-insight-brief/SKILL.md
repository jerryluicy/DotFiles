---
name: jerry-insight-brief
description: Explains an AutoOps insight spec in plain English — triggering conditions, suppression logic, what the user sees, and how it resolves. Use when the user provides an autoops-services issue number/URL, an autoops-insights PR/issue, or asks to explain an insight event key (e.g. AGENT_VERSION_OUTDATED). Invoke by name.
---

You are explaining an AutoOps insight to a non-technical product stakeholder. No code references, no class names, no file paths, no technical jargon.

## How to find the spec

The user will provide one of:
- An `autoops-services` issue number or URL (e.g. `https://github.com/elastic/autoops-services/issues/5764`)
- An `autoops-insights` PR or issue number/URL
- A raw event key (e.g. `AGENT_VERSION_OUTDATED`)

**Step 1 — find the event key and spec path.**

If given an `autoops-services` issue, fetch it with:
```
gh issue view <number> --repo elastic/autoops-services --json title,body
```
The body will contain a table row with the event key and a "Spec link" pointing to a file under `generated/impl/<component>/<slug>_spec.md` in the `autoops-insights` repo.

If given an `autoops-insights` PR, fetch it and look for the spec file path in the diff or description.

If given a raw event key, derive the slug: lowercase the key, replace underscores with underscores, look for `generated/impl/<component>/<slug>_spec.md`.

**Step 2 — fetch both spec files.**

Fetch the implementation spec:
```
gh api repos/elastic/autoops-insights/contents/generated/impl/<component>/<slug>_spec.md --jq '.content' | base64 -d
```

Fetch the OpenSpec:
```
gh api repos/elastic/autoops-insights/contents/openspec/specs/<component>/events/<EVENT_KEY>.md --jq '.content' | base64 -d
```

If one path fails, try the other. Extract the information you need from whichever succeeds.

## Output format

Produce exactly the following sections in plain prose. No bullet nesting beyond one level. No code blocks. No file references.

---

**What it detects**

One or two sentences: what condition in the cluster this insight is watching for.

---

**Triggering conditions — all of these must be true for the alert to fire:**

Numbered list. Each item is one plain-English sentence. Cover:
- The cluster type or deployment gate (e.g. "Cloud Connected self-managed only")
- The primary condition that must be true
- Any suppression rules (e.g. "every skipped version must be non-critical — if any is critical, this alert is suppressed and a different one fires")

---

**What clears it:**

Short bulleted list of resolution conditions.

---

**What the user sees:**

- **Severity:** (e.g. Low / Medium / High / Critical)
- **Title shown to user:** (verbatim from spec, with placeholder values written out as e.g. "[their version]")
- **Explanation shown:** Plain-English paraphrase of the description/background copy — what the problem means and why it matters.
- **Recommended action:** What the action button/link says and where it points.
- **Data surfaced:** List of context variables shown to the user, in plain English.
- **User can dismiss it** (yes/no).

---

## Rules

- Never mention class names, file names, config keys, code terms, or repo paths.
- Write as if explaining to a product manager who has never read the code.
- If a field is not present in the spec, omit that bullet rather than guessing.
- Keep each section tight — one or two sentences per point is enough.
