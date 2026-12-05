---
name: apm
description: Notes for querying AutoOps APM traces in Kibana (index, fields, ES|QL and KQL queries, how to prove an endpoint or job is not called). Use when checking APM or traces, whether an endpoint is called, or traffic to an endpoint.
---

# #APM

## Where
- Kibana, Observability, Discover, ES|QL mode. The APM Applications pages show the same data.
- An agent runs the same queries with the `autoops-o11y` skill (Vault login, then `make esql`).

## Index
- Use `*:traces-apm*`. The trace data sits on remote clusters, so plain `traces-apm*` returns nothing.
- Quickest way to confirm the index: the "Open full trace in Discover" button on a trace sample opens Discover with the right `FROM`.

## Fields
- `url.path`: concrete path, with real IDs. Filter on this. `*/<name>` excludes longer paths such as `<name>/v2`.
- `service.name`: the service that received the call, not the caller. `processor.event == "transaction"` is the receiving side.
- `transaction.name`: templated path (`{accountId}`), good for grouping. `transaction.name` and `span.name` are `Class#method` for traced methods and jobs.
- `cloud.region` or `labels.cloud_region`, `labels.cloud_provider`, `service.environment`, `kubernetes.pod.name`, `event.outcome`: where and how it ran.
- `transaction.representative_count`: 1 divided by the sample rate. 1 means every trace is stored.
- Unsure a field exists: run the same `FROM` with `| LIMIT 1` and read the columns.

## Queries
- Services: `FROM *:traces-apm* | WHERE processor.event == "transaction" AND service.name LIKE "autoops-*" | STATS calls = COUNT(*) BY service.name | SORT calls DESC`
- Is an endpoint used: `FROM *:traces-apm* | WHERE processor.event == "transaction" AND url.path LIKE "*/<name>" | STATS calls = COUNT(*), last_call = MAX(@timestamp) BY url.path, service.name`
- Sampling of the receiving service: `FROM *:traces-apm* | WHERE processor.event == "transaction" AND service.name LIKE "*<service>*" | STATS min_rc = MIN(transaction.representative_count), max_rc = MAX(transaction.representative_count)`
- APM UI search box (KQL): `url.path : *<fragment>*`

## Proving a call is dead
- Set the time picker past the longest schedule period, up to the retention (about 10 days), in every environment. Empty means "not seen in N days", not "never".
- Run a control first: the endpoint query on a busy endpoint of the same service. If the control is empty, the query, the index or the instrumentation is wrong, not the call.
- No service of the target in the service list means it is not instrumented. Use its logs instead.
- Only sampled traces are stored. An empty result proves absence only if both sampling values are 1 (§Queries). Otherwise use logs.
