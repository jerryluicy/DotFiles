---
name: jerry-long-running
description: Rules for a task the user starts before leaving, which the agent must finish alone without asking questions, within 20 minutes, with a backup so every edited file can be restored exactly. Use when the user says they are about to start or leave a long-running task, or asks to work unattended. Also invoke by name.
---

# Jerry Long Running

The user starts the task and leaves. They expect it done, or stopped safely, when they return.

## Rules

0. **Check for hard blocks first** (below), before anything else. It is the only time you ask.
1. **Never stop to ask after that.** Where you would ask, pick the safest assumption, keep going, and note the question and your choice. This replaces the "plan first and wait" rule for this task.
2. **Stop at 20 minutes.** Note the start time. At 20 minutes, stop, even mid-step, and report. Do not spend more tokens to finish. Check the clock between steps.
3. **Apply `jerry-restart-infra`.** Restart only the local infra the task needs, then prove it is ready. Its scope limits stay.
4. **Back up before the first edit** (below).
5. **Keep the other standing limits.** No `git add`, commit or push. No posting to GitHub or Slack. Nothing outside the request. A decision only the user can make waits for the end.

## Hard-block check

A command that needs approval stalls the whole run once the user leaves. So find these while they are still there.

- List the commands the task will need: build, test, infra, stack, network, and writes outside the workspace.
- Run each one now in its cheapest safe form (a version flag, a read-only check, a dry run), not the real work. Treat a sandbox denial, a permission prompt, a hook refusal or a missing tool as a hard block.
- Ask for approval right away for every blocked command, in one message, with the exact command and why the task needs it. Use the permission request the shell tool offers where it has one. Wait for the answer; this is the user's last chance to unblock the run.
- A command the user refuses, or that a hook forbids (for example a push), is not worked around. Plan the task without it and note it for the final report.
- Do not start the real work until every blocked command is approved or dropped.

## Backup

Make it before the first edit, so every file can go back byte for byte.

- In a git repo: run `git stash create` (it saves tracked changes as a commit and leaves the tree and index untouched; it prints nothing when the tree is clean), then `git stash store -m "long-running backup <time>" <hash>` so the commit is kept. Untracked files are not in it: copy each untracked file you will edit, and list the untracked files that exist now, so files you add can be told apart later.
- Also copy every file you will edit (tracked or not) into a backup folder in the scratchpad or temp directory, keeping relative paths. Copy a file the first time you touch it, before the change. This copy is what makes the restore exact.
- Not in a repo: use only the folder copy. Choose the files by judgement: those you will edit, plus the config they depend on.
- Never edit files outside the backup's reach without copying them first. Never drop the stash.

## Final report

Lead with whether the task finished or hit the 20-minute limit. Then give:

- what was done and the test or run evidence;
- the assumptions you made, each as a question for the user to confirm;
- the backup location, the stash hash, and the exact command to restore;
- what is still running (infra, stack) and what is left undone.
