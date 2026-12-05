---
name: jerry-planning
description: Produces a structured three-phase plan for a non-trivial code change. Phase 1 and Phase 2 both describe the change itself — Phase 1 is a short, high-level business-behavior view; Phase 2 is a more detailed, file-by-file technical view of production code only (each bullet leads with a one-sentence logic summary, then technical detail). Phase 3 is about tests and owns all test file and fixture changes. Use when the user asks for a plan, wants to scope work, is deciding whether to proceed with an implementation, or invokes this skill by name.
---

**Model/effort:** This skill MUST run on the most capable model (Opus) at high reasoning effort. Unless already on Opus at high effort, switch before proceeding — this is a requirement, not a suggestion.

# Jerry Planning

Produce three plans, in this exact order and under these exact headings, before writing any code:

1. **High-level plan** — describes **the change itself** at a short, business/behavior level.
2. **Technical plan** — describes **the same change**, in more detail, file by file.
3. **Test plan** — describes **the tests** that verify the change.

**Phases 1 and 2 both cover the change itself.** They differ only in altitude: Phase 1 is short and describes behavior; Phase 2 is longer and describes mechanics. Neither is a replacement for the other — a good brief has both.

**Phase 3 is exclusively about tests** — what verifies the change, not the change itself.

Nothing else in the response unless the user asks a follow-up. No pre-amble, no "here's the plan" restatement, no closing recap.

---

## Phase 1 — High-level plan (the change, short & behavioral)

Describe the **business/behavior change** as a user or operator would perceive it. Structure it as **existing behavior** contrasted with **modified behavior**.

**Keep it concise.** The "modified behavior" section lists only what actually changes. Do not restate behaviors that stay the same ("X still works as today") and do not list known limitations or pre-existing gaps there — if unchanged behavior or a carried-over limitation is genuinely worth flagging, put it in one short "Unchanged / carried over" line at the end, not interleaved with the changes.

**Must include:**
- What the system does today for each relevant input case (the "existing behavior" section).
- What the system will do after the change for each of those cases (the "modified behavior" section).
- Any **side effects** that appear, disappear, or shift: writes to the database, publishes to a queue/topic, calls to other services, files written, external APIs invoked, caches populated, metrics emitted. Be explicit — "no DB write, no downstream call, no event published" is as important as listing the ones that DO happen.
- The externally-observable response (status code, high-level shape) if it changes.
- Any coordination or ordering constraint with other changes (e.g. "must ship after ticket X so downstream can interpret the new response").
- **Name every component explicitly** when describing components calling each other: always say which named service/component calls which (e.g. "AMS calls user-management's registration endpoint", not "the service calls the API"). Never leave a caller or callee implicit or generic.
- **Name every token/credential specifically** — never say "the token" bare. Say which one: "the AutoOps (opster) token", "the ES service-account token", "the traffic-filter token". If multiple tokens/credentials flow through the change, disambiguate each mention.

**Must NOT mention:**
- Exception classes, `try`/`catch`, exception mappers, error types, class hierarchies.
- Web-framework specifics (JAX-RS, Spring, Express, Rails, etc.), annotations, filters, middleware.
- Language-level details (type signatures, generics, ORM specifics, module paths).
- File names, method names, or line numbers.
- Testing framework details.
- Internal method return values or thrown exceptions (e.g. "returns false", "returns Optional.empty()", "throws NotFoundException") — describe the operator-visible consequence instead.

Think of this section as what you would put in a design doc for a non-engineer reviewer or a PM: only what the system does and doesn't do, and what side effects each behavior has.

## Phase 2 — Technical plan (the same change, in more detail)

Same change as Phase 1, expressed in engineering detail. This is where framework and language details belong.

- Use a numbered list; **one file per bullet** (or one closely-related group of files if they're moved/created together).
- For each bullet:
  1. File path as a **clickable markdown link** — `[filename.ext](/absolute/path/filename.ext)`, or `[filename.ext:<line>](/absolute/path/filename.ext:<line>)` when referencing a specific line. Never use a `#L<line>` anchor or a relative target: they do not click in the terminal. Never bare code-font paths for existing files. For files that don't exist yet, use code font and mark them "(new)". The same applies to file references in the Test plan.
  2. **A single short sentence describing the logic change** at a higher level than the technical wording — what this file's role in the change is, in one line. This is not a repeat of Phase 1's behavior narrative; it's the file's slice of it. Keep it plain — no framework or language jargon.
  3. **One to three short lines of technical detail** — exactly what changes and where. Reference specific method names or line numbers when it aids location; don't paste code.
- **Production code only.** Never list test files, test fixtures, or test data here — every test-related file change (new/edited test files, fixtures, testdata, mocks) belongs in Phase 3. Non-test supporting files (changelog fragments, docs, config) stay in Phase 2.
- Include a **pre-flight / out-of-scope** trailing bullet listing anything explicitly not touched (shared libraries, DB schema, other callers you verified are safe, other services). This prevents scope creep and calls out coordination boundaries.
- Do not restate the business reasoning — that belongs in Phase 1. The logic sentence for each file is scoped to *that file*, not the whole change.

Rule of thumb: if a section grows past ~4 lines of prose for one file, it belongs in code review comments or the PR description, not in this plan.

Example bullet format:

```
N. `path/to/file`
   Logic: <one-line, plain-language description of this file's role in the change>.
   Technical: <one to three lines of engineering detail — method names, framework specifics, exact edits>.
```

## Phase 3 — Test plan (how the change is verified)

This phase is **only about tests** — do not describe production-code changes here. **One line per test**, describing what behavior it verifies at a high level. No test code, no assertion details, no mock setup, no fixture data.

Structure:

- Group by test type (unit, integration, end-to-end) using short subheadings.
- Under each subheading, either extend an existing test file or create a new one — say which (clickable link, or code font + "(new)"), but don't detail the mocking framework or setup.
- Each test bullet is one line: `test_name_or_scenario` — one sentence on what behavior it pins down.
- This phase owns **all test file changes**, including new/edited fixtures and testdata files. List each such file once, with one line on what scenario it represents (not its contents).

Include both the **new behavior cases** (what this change adds) and the **regression cases** (existing behavior that must keep working). Skip a test type entirely if it doesn't apply — don't add empty sections.

---

## Format contract

- Use exactly these three top-level headings, verbatim: `## High-level plan`, `## Technical plan`, `## Test plan`.
- No emojis unless the user explicitly asks.
- No trailing "let me know when to proceed" — the user will say when.
- If any phase is genuinely empty (no changes of that kind), say so in one line under the heading rather than omitting the heading.

## When NOT to use this skill

- The task is a one-line, obvious fix (typo, single-value change, trivial rename).
- The user asked a question, not a request for implementation planning.
- The change spans so many files that a three-phase brief would be less useful than a design doc — say so and offer to write the doc instead.

## Related conventions

If the codebase has a CLAUDE.md, AGENTS.md, or similar guidance file, respect its rules for file layout, testing conventions, and naming when writing Phase 2 and Phase 3. This skill governs the **structure of the plan itself**, not the coding conventions of the target repo.
