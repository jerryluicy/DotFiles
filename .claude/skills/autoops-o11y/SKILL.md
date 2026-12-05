---
name: autoops-o11y
description: Points agents in any repo to the AutoOps overview-cluster query tool and skills in the local autoops-cluster-mgmt checkout. Use when asked to run an ES|QL or search query on AutoOps logs or metrics (qa, staging, production), check an alert rule, SLO or dashboard against real data, or find or write an alert runbook — from a repo other than autoops-cluster-mgmt.
---

# AutoOps o11y (pointer)

`REPO=/Users/jerrylui/code/be/autoops-cluster-mgmt`

If the workspace is `$REPO`, skip this skill — its own skills already load.

1. If `$REPO/o11y/query/Makefile` is missing, stop and ask the user to `git pull` `main` in `$REPO`. Do not change that checkout yourself.
2. Read and follow `$REPO/.claude/skills/autoops-o11y-queries/SKILL.md` for queries, alert rules, SLOs and dashboards. Read `$REPO/.claude/skills/autoops-alert-runbooks/SKILL.md` for runbooks. They win over this file.
3. Run every `make` target from `$REPO/o11y/query`.
4. Reuse the credential file if it is there: if `$SCRATCH/<env>.env` exists and sourcing it sets `$AUTOOPS_QUERY_ENV` to that environment, do not log in again. Create it only when it is missing or for a different environment.
