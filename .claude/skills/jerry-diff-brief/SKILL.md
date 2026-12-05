---
name: jerry-diff-brief
description: Explains a set of code changes as a numbered, per-file brief. Each item pairs a clickable file link and 1+ concise business-behavior bullets with the actual diff of that file. Use when the user asks to see the diff, summarize what changed, explain implementation changes, or review a working-tree / branch delta. Also invoke by name.
---

# Jerry Diff Brief

Produce a per-file change brief. Each entry has three parts, in this order and nothing else:

1. A number.
2. A clickable file link + one or more short business/behavior bullets.
3. The actual code diff for that file.

Use this when explaining implementation changes, showing a working-tree/branch delta, or answering "what changed?".

## Format contract

For each changed file, in a numbered list:

````markdown
1. **[<basename>](<absolute-path>)** `:<start-line>`
   - <business/behavior bullet — what changes for the caller or the system>
   - <optional additional bullet, only if it clarifies>

   ```diff
   @@ -<old-start>,<old-count> +<new-start>,<new-count> @@
   <actual diff hunks — trimmed to relevant lines>
   ```

---
````

- **Numbering** is 1, 2, 3, ... across all files in the response. Continues even for files with "no runtime behavior change" (e.g. visibility widening, spec-only additions).
- **File link** is the basename inside `**[...]()**`. The URL is the absolute path on disk (typically starts with `/`). Do not use `file://`. Do not use relative paths. Always use the full absolute path so the link is clickable in IDE integrations.
- **Line number** — append `` `:<start-line>` `` after the closing `**` of the file link, using the first changed line number of the first hunk in that file. This makes the link navigable to the right spot.
- **Bullets** are business/behavior focused: what the system does differently now, what side effects appear or disappear, what the caller sees. Framework/type mechanics only if they aid understanding. Aim for 1 bullet; use 2-3 only if a single sentence would lose clarity. No trailing period on bullet fragments.
- **Diff** is a fenced code block with the `diff` language tag. Every hunk MUST start with a standard unified-diff hunk header: `@@ -<old-start>,<old-count> +<new-start>,<new-count> @@`. Show only relevant hunks; drop untouched context lines outside the change window. For repetitive changes (e.g. `public` added to five methods), compact them — 5 short before/after pairs is fine, don't repeat the full function body.
- **`---` separator** between items (a horizontal rule on its own line surrounded by blank lines).
- The last item does not need a trailing `---`.

## What to include and what to leave out

- Include: production code changes, config, specs (OpenAPI, HOCON), migrations.
- Exclude by default: test files, test scaffolding, IDE files, generated code — unless the user explicitly asks for tests or "all changes".
- If the user asks for "the actual implementation" or "the diff", assume production only.
- If a change is spec-only or visibility-only, still list it — but say "no runtime behavior change" as the first bullet, then briefly describe what the change enables.

## Diff hygiene

- Prefer minimum-context diffs. Show new/removed lines plus 1-3 lines of anchoring context above/below if it helps. Do not paste the entire file.
- Elide large repetitive additions (long YAML/spec files) with `# ...` or `{ ... }` where readable — but note the actual file has every field expanded. Never fabricate content.
- For imports, only show the new/removed import lines plus one anchoring existing import above, not the whole block.

## Response shape

- No preamble. Start the response with `1. **[...`.
- No trailing summary/recap table. The list itself is the summary.
- If the user later asks for a recap that flattens the list, that is a separate request.

## Example

````markdown
1. **[UserService.java](/Users/name/repo/src/main/java/com/foo/UserService.java)**
   - Suspended users are rejected at login instead of receiving a token
   - No token minted, no login event published

   ```diff
    public Token login(String email, String password) {
   +    if (user.getStatus() == UserStatus.SUSPENDED) {
   +        throw new SuspendedUserException("User is SUSPENDED");
   +    }
        return tokenService.mint(user);
    }
   ```

---

2. **[SuspendedUserExceptionMapper.java](/Users/name/repo/src/main/java/com/foo/SuspendedUserExceptionMapper.java)**
   - Translates the exception into HTTP 403 with `type="USER_SUSPENDED"` so callers can distinguish deliberate rejection from a generic failure

   ```diff
   +@Provider
   +public class SuspendedUserExceptionMapper implements ExceptionMapper<SuspendedUserException> {
   +    @Override
   +    public Response toResponse(SuspendedUserException e) {
   +        return Response.status(403).entity(new ErrorResponse("USER_SUSPENDED")).build();
   +    }
   +}
   ```
````
