# Infra Context

Reference for reaching AutoOps environments: login commands, kubectl, APM, PagerDuty, etc.
Agents (Claude, Cursor): read this file when asked how to reach QA / staging / prod.
Add new sections below as they are discovered.

## Teleport (`tsh`) login

### QA and staging (same proxy for both)

```bash
tsh login --proxy=teleport-proxy.staging.getin.cloud --auth=okta
```

### PROD

```bash
tsh login --proxy=teleport-proxy.secops.elstc.co --auth=okta
```

## AutoOps UI links

Log in to the Cloud console first (QA: https://console.qa.cld.elstc.co, prod: https://cloud.elastic.co).
Source: `helm/autoops/conf/<env>/app.config.json` (`CLIENT_AUTOOPS_URL`) in elastic/cloud-ui.

- QA: `https://app.auto-ops.console.qa.cld.elstc.co`
- Staging: `https://app.auto-ops.staging.found.no`
- Prod: `https://app.auto-ops.cloud.elastic.co`

Paths (same on every host):
- Deployment page: `/regions/<region>/organizations/<orgId>/deployments/<deploymentId>/deployment`
- CCM cluster page: `/regions/<region>/organizations/<orgId>/clusters/<ccmResourceId>/cluster`
- Serverless project: `/regions/<region>/organizations/<orgId>/projects/<resourceId>/<search-tier|storage-tier>`

## "Prod <cloud>" means the biggest region of that cloud

When Jerry says "prod aws", "prod gcp" or "prod azure" he means the biggest prod region of that cloud provider, always the biggest one.

- Prod AWS: `prd-awsuse1-hosted-1` (us-east-1). Source: elastic/autoops-services#6922.
- Prod GCP: _TODO: not determined yet. Ask Jerry or measure it (for example the row count of `usermanagement.account_cluster`), then record it here._
- Prod Azure: _TODO: same as GCP._

## Finding the Postgres host (QA and prod)

Run `bash ~/.claude/skills/connecting-gcp-azure-postgres/pg-tunnel.sh --get-cred <cluster>` (for example `prd-awsuse1-hosted-1`). It prints `user=... database=... host=...` and copies the password to the clipboard. Use this when the JDBC startup line has rotated out of the `autoops-user-management` logs (it has on prod AWS). Prod AWS host (checked 2026-12-04): `production-opex.cz0ecw6iumvz.us-east-1.rds.amazonaws.com`, user `pgadmin`, database `postgres`.

## kubectl

_TODO_

## APM links

_TODO_

## PagerDuty alert links

_TODO_
