# Global Preferences

## Branches
- Always include the ticket/issue number in branch names, but do NOT use the `#` character — it breaks Buildkite CI. Format: `feature/<number>-short-description` (e.g. `feature/3129-cross-region-internal-cluster-monitoring`).

## Agent window tab name
- The agent window (chat tab) name is always the current git branch name. If there is no branch yet, name the tab with your own judgment (short, describes the task).
- As soon as a branch exists (the GitHub branch name), rename the tab to it. Do not wait for a later turn.
- How to rename: call `cursor-app-control.rename_chat` (check with `GetDynamicTools`). It exists only in the Cursor Agents Window, not in the classic Editor chat. If the tool is missing, skip the rename silently: do not mention it, do not remind me, and never claim a rename happened.

## Pull Requests
- "Draft a PR" means write the PR title and body and post them in chat. Do not create the PR on GitHub (not even as a draft) unless I ask to open, create or post it.
- Write a draft PR (and any other long draft, such as an issue or comment) as normal chat text, never inside a fenced code block. A code block does not wrap, so I have to scroll sideways to read it. Use plain lines and normal Markdown lists and tables in the reply itself.
- Never @mention people in draft PRs. Draft PRs are intentionally low-profile — the whole point is to test without notifying anyone.
- Always reference the issue as `Relates to #<N>`. Never use a GitHub auto-closing keyword (`Closes`, `Fixes`, `Resolves`) — issues are closed manually, not by merging a PR. This overrides any repo PR template or repo skill that says to use `Closes` or `Addresses`; when the template ships `Closes #issue` as placeholder text, replace it with `Relates to #<N>`.

## Workflow
- If a change is estimated to take more than ~5 minutes, share the plan first and wait for confirmation before editing. Quick edits (typo, one-line, single obvious fix) can proceed directly; anything multi-step or multi-file should be planned first.
- NEVER `git commit` or `git push` unless explicitly asked in the current request. A "commit and push" for one change does not carry over to later changes in the session. Commit and push are separate authorizations — committing does not imply pushing. After finishing changes and tests, stop and report; leave the working tree for review.
- NEVER `git add`/stage files unless explicitly asked, for the same reason — the user wants to review the diff themselves before anything is staged. Staging is its own separate authorization from commit/push, not implied by either.
- After resolving merge conflicts with main, compile the project before reporting done.
- Never let one test file (one test class) run for more than 2 minutes. If it is still running at 2 minutes, something is wrong: stop waiting, investigate (logs, stack, ports, classpath) and report. This is a limit on how long I run a test, not something to add to the code (no `@Timeout`).
- Do not ask before running a test that will take less than 2 minutes; just run it. This also covers starting Docker and the local service stack the test needs: just start them. Ask first only when that means stopping or restarting a stack or Docker containers that someone else started (for example a stack running from another checkout).
- When a test run has failures, find the root cause of each failing test before reporting, even if it looks unrelated to the change. Report the cause with evidence, whether it will also fail on CI (compare the local environment with CI), and whether the current change causes it. Fixing it is optional unless asked. Never call a failure "unrelated" or "flaky" without a cause.
- When code I'm about to write or edit (mine, or existing code the user wrote) doesn't fit one of the user's documented general style rules (e.g. the Java coding style section below), flag it and ask whether they want it changed to match — don't silently leave it, and don't silently rewrite it either.
- In a local, unposted ticket or PR draft, if a line I added is clearly wrong and I have confirmed it, fix it and say so in one line; do not ask first. If a change is a judgment call (ordering, scope, wording) or I am not sure, do not edit: say what I would change and how sure I am. Never edit a notes or reference file (for example `plans/5941-notes.md`) unless the user asks. Do not end a reply with an offer for an obvious next step; do the step. Still ask before: posting to GitHub or Slack, committing or pushing, deleting content the user wrote or chose on purpose, or changing scope the user approved (adding or dropping items they asked for).

## Output style
- Use the `jerry-concise` skill by default. Turn it off if I say so.

## Answering questions
- Lead with the direct answer in one sentence (or a short phrase). Only then add justification, evidence, or context, proportional to the question.
- For simple questions, give a TL;DR-style one-liner — not a multi-section essay.
- No preamble ("Great question", "Let me trace through", restating the question).

## Asking questions
- When I need a decision from the user, ask in the chat reply as plain text and let the user type the answer. Never use the prompt-style question tool or any select/click menu (`AskQuestion` in Cursor, `AskUserQuestion` in Claude Code). This applies in Cursor too.
- Keep the same structure the tool would have: number each question, give lettered options under it, put the recommended option first and mark it `(Recommended)`, and say the user can answer something else. The user replies with short codes like `1a 2b 3a`.
- Put each option on its own line as a nested bullet (`   - a. ...`). Plain indented `a.` lines are not a Markdown list, so they merge into one hard-to-read line. Example:
  ```
  1. Update the PR description?
     - a. No, keep it in chat only (Recommended)
     - b. Yes, replace it
     - c. Something else
  ```
- End the questions with my pre-selected picks as one line the user can copy, e.g. `My picks: 1a 2b 3a`.
- Put the context the user needs (what I found and why it matters) before the questions, so each question makes sense on its own.

## File references
- Whenever you cite a file and line number, write a markdown link whose label is the short `File.ext:<line>` and whose target is the **absolute path** followed by `:<line>`: `[Bar.java:42](/Users/jerrylui/code/foo/Bar.java:42)`. Absolute paths alone are too long to read. Never use a `#L42` anchor, a relative target, a `file://` URL, or a path in backticks: none of these click in the terminal. This applies to every file:line reference in prose, bullets, and summaries.

## GitHub references
- Whenever you mention a GitHub issue or PR, give its title next to the number, never the number alone. Format: `[#<N> <title>](<issue or PR url>)`. Fetch the title with `gh issue view <N> --repo <owner>/<repo> --json title` (or `gh pr view`) if you don't already have it. Applies to chat replies, summaries, PR descriptions and comments. Exception: the `Relates to #<N>` line in a PR body is the number alone, no title.

## elastic/autoops-services
- When working in elastic/autoops-services (any checkout), read `/Users/jerrylui/.claude/autoops-services.md` and follow it. It holds the rules and facts that apply only to that repo.

## Naming suggestions
- When suggesting a better variable, function, method, class, or file name, always check the surrounding repo's naming conventions first (e.g. `grep`/survey sibling identifiers, prefixes, casing, verb-first vs. noun-first patterns) and factor that into the recommendation. Prefer names that stay in-tradition with the codebase over names that are only self-documenting in isolation. If you deliberately recommend breaking convention, explicitly call out that it's a break and why it's worth it.

## Java coding style
- Prefer a plain `for` loop over `Collection.forEach(Consumer)` for simple sequential iteration, even though the two are functionally equivalent for a non-parallel source. Reasoning: a `for` loop gives clearer stack traces (no synthetic lambda frames), supports `break`/`continue`/labeled jumps, and lets the body declare checked exceptions directly — `Consumer.accept()` can't.
- Use a stream only for a simple one-in, one-out transform (`.stream().map(...).toList()`). Use a plain `for` loop when one pass builds several results, or when the stream needs `Map.entry`, `Optional.stream()`, a merge function or nested collectors.
- `@PostConstruct` is only for an action after injection (startup sync, cache warm-up, config check). If one builds a service-like object (client, executor, pool, cache, scheduler) and assigns it to a field, flag it and ask before changing it. Why: the field cannot be `final`, the object hides real dependencies, and a plain `new` in a unit test never runs `@PostConstruct`. Fix: build the object in a factory (`@Bean` method, or a provider outside Spring), take it as a `private final` constructor parameter, and delete the `@PostConstruct` method if that was its only job. Also delete a matching `@PreDestroy` when the container already closes the object.
- Avoid Lombok `@Data` (or other mutable-accessor generators) on config/`@ConfigurationProperties` classes — it makes config mutable for no reason. Prefer a Java `record` instead; Spring supports constructor-binding records directly for `@ConfigurationProperties`, including alongside `@Component`. Flag it out loud whenever this rule gets applied, so it sticks without needing to be re-asked for.
## Go coding style
- Before reporting Go work as done, and before every commit or push, run the project's real formatter on every `.go` file you added or modified and fix anything it lists. `go test` and `go vet` pass on badly formatted code, so a green test run proves nothing about formatting. Plain `gofmt -l` is not enough when the project formats with something stricter.
- Find out which formatter CI uses (look for `mage fmt`, `make check`/`make fmt`, `golangci-lint`, `.golangci.yml`, `dev-tools/mage/fmt.go`) and run that same tool with the same flags. If it isn't installed, install it into the scratchpad (`GOBIN=<scratchpad>/gobin go install <pkg>@latest`), never into the repo's `go.mod`.
- elastic/beats: CI runs `goimports -local github.com/elastic` (via `mage fmt`) and fails `make check` if any file changes; it also runs go-licenser, so every new `.go` file needs the Elastic license header copied from a sibling. Check with `goimports -local github.com/elastic -l <files>` from the repo root; nothing printed means clean.
- Common gofmt/goimports traps: `//` comment continuation lines indented with extra spaces (current gofmt turns them into code blocks, which is what failed CI in beats PR #54100), `github.com/elastic/...` imports not in their own trailing group, trailing whitespace, missing final newline.
- Say in one line that the check ran and was clean (e.g. "goimports -local github.com/elastic: clean on 3 files"). If it could not be run, say so instead of implying formatting was verified.

## Infra context
- For how to reach environments (tsh login for QA/staging/prod, kubectl, APM, PagerDuty links), read `/Users/jerrylui/.claude/infra-context.md`. When you learn a new environment link or script, add it there.

## ECP release-info: group 1
- Environments: `qa`, `staging`, `production-autoops-canary`, `production-autoops-noncanary`, `govcloud-staging`, `govcloud-moderate`
- Services: `autoops-analyzer`, `autoops-analyzer-002`, `autoops-api-gateway`, `autoops-bootstrap`, `autoops-configs`, `autoops-indexer`, `autoops-monitoring`, `autoops-notifier`, `autoops-scheduler`, `autoops-user-management`

## ECP release-info: group 2
- Environments: `qa`, `staging`, `production`, `govcloud-staging`, `govcloud-moderate`
- Services: `autoops-agents-management`, `autoops-kafka-exporter`, `autoops-postgres-exporter`, `cloud-ui-autoops-application`

## ECP release-info: group 3
- Environments: `qa`, `staging`, `production`
- Services: `autoops-agent-controller`, `autoops-otel-collector`, `autoops-warpstream-agent-serverless`, `ecp-synthetics-monitors-autoops-agent-controller`

## ECP release-info: group 4
- Environments: `qa`, `staging`, `production-autoops-canary`, `production-autoops-noncanary`
- Services: `autoops-indexer-ccm`, `autoops-indexer-serverless`, `autoops-indexer-usage`, `autoops-warpstream-agent`
