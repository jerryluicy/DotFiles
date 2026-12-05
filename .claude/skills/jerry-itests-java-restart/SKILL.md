---
name: jerry-itests-java-restart
description: Jerry's permission rule for running ITests in autoops-services. Start the Docker infra without asking if you or Jerry stopped it for the task, and start or restart the Java service stack without asking only if you started that stack yourself; never stop any other Java stack. Use before running any *ITest, or whenever AGENTS.md or run-itests says to ask before starting the stack.
---

# ITests: restart the Java side only if you started it

Jerry's standing permission, for the autoops-services repo only. It overrides the "ask before starting Docker or the stack" rule in `AGENTS.md` and `run-itests`, but only for the cases below. Start the Java stack only when the Docker infra is up (`make docker-check` passes and the containers are running).

- **No Java stack is running**: start `make start` from the checkout under test in the background and run the ITests, without asking.
- **You started the running Java stack in this session**: tear it down and restart it without asking.
- **A Java stack is running that you did not start** (Jerry's own stack, any checkout): never stop it, and do not ask to. Report that it is running and that you did not run the ITests, or run them against it only if it is built from the checkout under test.
- **Docker infra is stopped, and you or Jerry stopped it for this task**: run `make docker-up`, wait until Elasticsearch answers, then `make warm-up`, without asking. Then start the Java stack.
- **Docker infra is down for any other reason, or must be restarted**: ask first. Never run `make docker-down` without being asked.
- After the run, stop the stack you started. Say in the report which stack you started and stopped.
