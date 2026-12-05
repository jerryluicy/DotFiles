---
name: jerry-repeat
description: Repeats an earlier reply from this conversation word for word, adding a clickable file link with a line number wherever the original named a file or code location without one, or with a link that does not click. Use when the user says "repeat", "say that again", "repeat the whole reply", "I forgot", or invokes jerry-repeat by name; a sentence after the name says what to repeat.
---

# Jerry Repeat

The sentence after the skill name says what to repeat (a whole earlier reply, or part of one). Output that text again **exactly as written**, with two exceptions: file links and parts the conversation has since made untrue.

## Rules

1. **Same text.** Keep every word, heading, number, verdict and the order. Do not summarize, reword, re-judge, or add a preamble such as "Here it is again". Where a later message has clearly made a statement untrue (a decision changed, a fact corrected, a plan revised), use the current version of that part. If unsure it went stale, keep the original text and ask.
2. **Which reply.** Take the most recent reply that matches the sentence. If two replies match equally, ask which one.
3. **Part of a reply.** If the sentence asks for part ("the rest", "items 4-12"), repeat only that part, still word for word.
4. **Add file links.** Wherever the original names a file or a line without a link, or with a link that does not click (a path in backticks, a `path:line` string, a relative path), turn it into a markdown link with a short label and the absolute path plus `:<line>` as the target: `[File.ext:42](/abs/path/File.ext:42)`. For a range, link the first line and keep the range in the label: `[File.ext:42–50](/abs/path/File.ext:42)`. Never use a `#L42` anchor, a relative target or a `file://` URL: they do not click in the terminal. Leave links that already work as they are.
5. **Check line numbers first.** The file may have changed since the original reply. Grep or read it, and link the line where the code is now. If any number changed, or you used a current version under rule 1, add one line at the top saying what you updated (for example "Line numbers updated to the current file."). If the code is gone, keep the original text and add "(no longer in file)".
