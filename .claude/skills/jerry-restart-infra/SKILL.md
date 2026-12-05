---
name: jerry-restart-infra
description: Restarts or brings up the local development infrastructure that the user's next task needs: the Docker containers started from the repository's compose files (including the local Postgres) and the local Java service stack, then verifies they are ready. Touches nothing remote or shared. Use when the user asks to restart, reset, tear down or spin up local infra or the local stack, or when a local integration test or run fails because the infra is down, stale or was restarted by the host. Not for deployed or remote environments.
---

# Jerry Restart Infra

Read what the user wants to do next, restart only what that needs, and prove it is ready. Invoking this skill is the approval the project's agent guide asks for before starting or stopping Docker and the stack. It covers local infra only.

## Scope: local only

Touch only:
- containers that carry this repository's compose project label (`docker ps --format '{{.Names}} {{.Label "com.docker.compose.project"}}'`);
- Java processes started from this checkout (the stack, a test JVM).

Never touch, and never ask to:
- anything reached through a tunnel, port-forward or remote login, and the processes that hold them;
- remote, shared or production services;
- containers with no label or another project's label: a local Kubernetes cluster, other projects' infra, agent containers started by tests (tests remove their own; remove one only when it is stale);
- volumes, images or `docker system prune`.

If a container's owner is unclear, leave it and say so. Local data and remote effects cannot be undone.

## Pick the minimum

"Run the test" with no test named means every test in the plan. Size the infra for the most demanding one.

- Compile or unit tests only: nothing.
- Tests that talk only to Elasticsearch: infra up and templates warmed, no stack.
- Tests or runs that call the services over HTTP: infra up, templates warmed, stack running on the current code.
- Code changed since the stack started: reinstall the changed modules, then restart the stack. The stack runs from the local Maven repo, not from `target/`.
- A container's config changed: recreate that container and its cluster peers, not everything.
- Tear everything down only when the user says clean or complete, or a partial restart did not fix it. It destroys local data.

## Steps

1. Look first: containers (running or exited), the stack process, Elasticsearch health, networks. A host or Docker restart leaves containers exited; starting them is enough.
2. Stop the stack by its main class (read it from the Makefile's start target, then `pgrep -f` on it) or its Maven exec process. Never a broad kill of Java or Maven: it also kills builds in flight and the IDE.
3. Bring up with the Makefile targets, in the order the `run-itests` skill gives (infra, wait for Elasticsearch, warm-up, stack). If a container runs with a local override (extra compose file or changed environment), bring it up with the same override: the plain target recreates it from the repo file.
4. Wait with bounded checks, never a foreground `sleep`: run the long command in the background, then watch a ready signal (Elasticsearch health, the stack's ready log line) with a timeout of a few minutes. On timeout, read the log tail and say why.
5. Verify the one thing the next task needs, not just that containers are up. A container being up does not mean Elasticsearch is ready.
6. Leave what you started running, and say what is running.

## When the next task is running tests

These limits replace the "few minutes" of step 4.
- Read the output or log at least every 30 seconds, more often when you can. Do not just wait for the exit.
- A test class should finish in under a minute. If one does not, something is wrong: stop waiting and find the reason in the log tail, the process and thread state, and the infra (a service down, the wrong network, a full disk). Fix it and rerun.
- Try fixes yourself. Do not ask the user whether to try this or that. The scope rules still apply, and nothing is committed or pushed.
- The whole request, restart included, takes at most 20 minutes. At the limit, stop and report what passed, what failed and the evidence for why.

## When the next task takes 5 minutes or more

The user usually sends this prompt before leaving and expects everything done on return. So do not stop to ask.
- Restart the infra and run the task to the end. Where you would ask a question, take the safest option that stays inside §Scope, and note the choice and the question.
- Ask all the noted questions together at the end, with the results.
- Keep the other limits: §Scope, no commit or push, and the time limit in §When the next task is running tests.
- A decision only the user can make (a remote effect, or work outside the request) is not done. It waits for the end.

## Traps

- Hostnames the tests use must resolve to localhost (`run-itests` lists them); a missing entry looks like a connection failure.
- A stale compose network with the environment's name makes agent-based tests attach to the wrong network. Remove only a network this repository's compose created and no container uses.
- Many test classes in one JVM can exhaust the OS thread limit. Run them in batches. The dying JVM leaves crash dumps in the module directory; they are untracked and can be tens of gigabytes. Delete only those files.
