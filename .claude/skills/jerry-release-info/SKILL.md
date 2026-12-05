---
name: jerry-release-info
description: >-
  Answers ECP release and deployment questions by calling the ecp-release-info
  MCP (namespace user-ecp-release-info). Use when the user asks about release
  status, deployment health, quality gates, ArgoCD sync, ECHKube, GitOps
  promotion PRs, deployment or eviction locks, the service or team catalog,
  ECP or Serverless pipeline steps, GPCTL, govcloud promotions, or the release
  dashboard. Also use when the user invokes jerry-release-info by name. Live
  status must come from this MCP; do not answer those questions from memory
  or from the repo.
---

# ECP release info

Live release and deployment answers come only from the `user-ecp-release-info` MCP. Do not infer status from this repo, from memory, or from GitHub.

## Required call

1. If this session has not already loaded the tool schemas, call `GetDynamicTools` with `namespace` `user-ecp-release-info`.
2. Call `CallDynamicTool` with `namespace` `user-ecp-release-info` and the tool below. Set `mcpDetails.description` to one sentence about the outcome. Pass only arguments the schema lists.
3. If the call fails with an authentication or authorization error, call `mcp_auth` on that namespace with empty arguments, then retry the original call once.
4. Answer from the tool result. If the call fails for any other reason, report the error. Do not fill in versions, health, locks, or links yourself.

## Which tool

| User is asking about | Tool | Arguments |
|---|---|---|
| Status of a team, service, environment, or everything | `get_release_status` | Optional `team`, `service`, `environment`. `view`: `summary` (default), `detail` (needs `service`), `locks`, or `full` (no other filters) |
| A failing or in-progress quality gate | `diagnose_deployment` | `aspect=quality_gates`, `service`, `environment` |
| ArgoCD OutOfSync or Degraded | `diagnose_deployment` | `aspect=argocd_sync`, `service`, `environment` |
| ECHKube or ECHServiceDeployment | `diagnose_deployment` | `aspect=echkube`, `service`, `environment`. Optional `app_name` |
| A promotion PR, an in-progress deploy, a deployment lock, or govcloud-high | `diagnose_deployment` | `aspect=gitops_pr`, `service`. Optional `hash`, `gitops_pr_url` |
| How a pipeline step or platform works (not live state) | `explain_pipeline` | `topic` from the schema. `service` and `environment` when the topic requires them |
| Which teams or services exist | `list_catalog` | `kind=teams` or `kind=services`. Optional `team` when `kind=services` |
| Opening the dashboard | `open_release_dashboard` | none |

Start with `get_release_status` when the scope is unclear. Follow its result into `diagnose_deployment` when an environment is failed, in progress, locked, OutOfSync, or Degraded. Use `explain_pipeline` only for static how-it-works questions.

When displaying environments, use `environment_order` from the payload when it is present.
