---
name: connecting-gcp-azure-postgres
description: Open a local psql tunnel to the AutoOps Postgres (Cloud SQL / Azure Database) behind a GCP or Azure hosted Kubernetes cluster (e.g. qa-gcpusc1-hosted-1), via a temporary postgres-jump pod and kubectl port-forward. Use when the developer asks to connect to, query, or port-forward the AutoOps / user-management Postgres on a GCP or Azure cluster.
---

# Connecting to GCP / Azure Postgres

**The tunnel is only for GCP and Azure.** There, Postgres is a managed database reachable only from inside
the cluster network. `kubectl port-forward` only reaches pods, so a **jump pod** running socat relays to the
database. **On AWS clusters (e.g. `qa-awseuw1-hosted-1`) no tunnel and no jump pod is needed**: do not run
`pg-tunnel.sh` there. Everything else is the same as GCP and Azure (VPN, `tsh login`, host and database name
from the JDBC URL in the `deploy/autoops-user-management` logs, same credentials secret), but `psql` connects
directly to the database host.
`/Users/jerrylui/.claude/skills/connecting-gcp-azure-postgres/pg-tunnel.sh` (next to this file) does all of it; read its header for usage
(`--help`).

> **Only tested end to end on GCP QA (`qa-gcpusc1-hosted-1`).** Requires VPN and `tsh login` to the
> proxy that owns the cluster (staging for QA and staging, production for prod).

## Rules

- **Schema-qualify every table in SQL you give the developer** (`<schema>.<table>`), even for a one-line
  query. User-management's tables are in the `usermanagement` schema.
- **Ask the developer before running the tunnel** — it may create a jump pod (a real workload in a
  shared cluster) and escalate to `cluster-admin` for 20 minutes.
- **Never print credentials into the chat**, and never read the secret
  `autoops/user-management-creds-postgres` yourself (no `kubectl get secret`). The only way the agent gets
  the credentials is the "Querying directly" flow below (`--get-cred`, password straight from the
  clipboard into `PGPASSWORD`, never echoed). Tunnel mode is safe to hand off: it prints only the
  username and puts the password on the clipboard.
- **Run the tunnel outside the agent sandbox.** A sandboxed forward passes the agent's own
  `pg_isready`, but the developer's GUI client gets `Connection refused`.
- **Delete the jump pod only when the developer asks**, with `--down <cluster>`. Ctrl-C keeps it. When
  stopping, remind them it is unmanaged (no Deployment, not in ArgoCD) and stays an open path to the
  database until deleted.

## Querying directly (agent runs the SQL; AWS, no tunnel)

The developer has approved this flow. When asked to query the DB, **do not ask for the username, the
password or permission to log in**; just run it. Auto-review may still show an approval card for the
`--get-cred` step: retry the same call with approval, never work around it.

1. Check the session first: `tsh status` (staging/QA proxy `teleport-proxy.staging.getin.cloud`, prod
   proxy `teleport-proxy.secops.elstc.co`). If expired, run `tsh login --proxy=<proxy> --auth=okta`
   (opens the Okta browser prompt; the developer completes it).
2. Host and database: `kubectl --context ecstaging-<cluster> -n autoops logs deploy/autoops-user-management --tail=-1`
   filtered to `jdbc:postgresql://[^ "?]+` (strip anything after `?`). QA AWS (`qa-awseuw1-hosted-1`) was
   `qa-opex.cvecass8qw4g.eu-west-1.rds.amazonaws.com:5432`, database `postgres`; re-check, it can change.
   `pg_isready -h <host> -p 5432` needs no credentials.
3. Credentials, in the same Shell call as the query, with outside-sandbox permissions. The script file is not
   executable, so call it with `bash`:
   ```
   OUT=$(bash ~/.claude/skills/connecting-gcp-azure-postgres/pg-tunnel.sh --get-cred <cluster> 2>/dev/null)
   export PGUSER="$(printf '%s' "$OUT" | sed -n 's/^user=\([^ ]*\).*/\1/p')"
   export PGPASSWORD="$(pbpaste)"; unset OUT
   psql -w -h <host> -p 5432 -d postgres ...
   ```
   Never `echo`, `printenv` or `env` these. Export **both** `PGUSER` and `PGPASSWORD` (a plain shell
   variable does not survive to the next call).
4. **Reuse the session.** The Shell tool keeps exported variables between calls. Before running
   `--get-cred` again, check `[ -n "$PGPASSWORD" ] && [ -n "$PGUSER" ]` (print only "set" or "not set"). If
   both are set, run `psql` directly. Re-run `--get-cred` only when the login fails (password rotated or
   `tsh` expired).
5. Do not put `set -e`, `set -u` or `pipefail` in the persistent shell (it can kill the session); use them
   in a subshell.
6. Do not wrap the flow in a script under `/tmp`; the developer skipped that approval. Keep it inline.
7. Read-only SQL by default. Export `PGOPTIONS='-c default_transaction_read_only=on'` with the other variables,
   so the server rejects `INSERT`, `UPDATE`, `DELETE` and DDL ("cannot execute UPDATE in a read-only
   transaction"; verified on QA). Never send `SET default_transaction_read_only`, `SET SESSION CHARACTERISTICS`
   or `BEGIN READ WRITE`, and never unset `PGOPTIONS`, unless the developer asks for a write.

## What the script does (GCP / Azure tunnel)

1. `tsh kube login <cluster>`, then `kubectl sudo --role cluster-admin -y` if the base roles cannot
   create pods or port-forward in `autoops`.
2. Reads the database host and name from the JDBC URL in `deploy/autoops-user-management` logs (the
   host comes from Consul, not Kubernetes config).
3. Reuses any Running `run=postgres-jump` pod, else creates `postgres-jump-<owner>` (`$USER`
   lowercased, other characters turned into `-`) and waits for `Starting socat` in its logs.
4. Forwards `127.0.0.1:<port>` (default `15432`) to the pod, reconnecting until Ctrl-C or the pod is
   deleted.

`--list-clusters` finds clusters running user-management, i.e. with Postgres.

## Troubleshooting

- `Forbidden` mid-session: the 20-minute escalation expired; the reconnect loop re-escalates, other
  modes need a rerun.
- `Error: EOF` from `kubectl sudo`: it was run without `-y`.
- Empty host: the user-management startup line rotated out of the logs — check an older pod
  (`kubectl -n autoops logs <pod> --previous`) or ask DevOps.
- Pod in `CrashLoopBackOff`: it installs socat with `apk` at startup and needs the Alpine mirrors;
  check `kubectl -n autoops logs postgres-jump-<owner>`.
- Kyverno rejects the pod without the hardware-profile nodeAffinity (keep it in the manifest); the
  `require-cost-attribution-tags` warning is harmless.
- The kube context is `ecstaging-<cluster>`, not the cluster name. `tsh kube ls` text output truncates
  names; use `--format=json | jq`.
- `autoops-postgres-exporter` is a metrics exporter, not the database.
- Broad greps across configmaps get blocked; scope reads to `autoops-user-management` and its logs.

These are user-management's own credentials — be careful with writes. Older versions are in
`~/.claude/backups/connecting-gcp-azure-postgres-SKILL.md.v*`.
