---
name: jerry-insight-snapshot
description: Triggers one analyzer insight on a real local cluster and metricbeat, confirms it reached the UI API, and exports the agent documents as a minimal snapshot ITest fixture. Use when asked to trigger, reproduce or verify an insight, or to build a snapshot fixture from a real cluster.
---

# Insight snapshot

Trigger one insight, confirm it reached the UI, hand back the §6 steps, and export the fixture (§8). The stack is the two
scripts in this skill's `scripts/` folder; their headers document steps and options, so don't restate them.

Replaces the old `running-e2e-locally` and `jerry-insight-ui-verify` skills — their flows are folded into §0–§7 here,
plus the new fixture-export step (§8). Came from `autoops-services` PR #6394, which was closed without merging; kept
here as a personal skill instead.

## 0. Setup (once per clone)

This skill's scripts assume they live inside the `autoops-services` checkout (they resolve paths relative to their own
location). Symlink them into the repo rather than copying, so a skill update here is picked up automatically:

```bash
cd <path to autoops-services checkout>
ln -sf ~/.claude/skills/jerry-insight-snapshot/scripts/e2e-up.sh scripts/e2e-up.sh
ln -sf ~/.claude/skills/jerry-insight-snapshot/scripts/e2e-metricbeat.sh scripts/e2e-metricbeat.sh
ln -sf ~/.claude/skills/jerry-insight-snapshot/scripts/ccm-seed.sh scripts/ccm-seed.sh
ln -sf ~/.claude/skills/jerry-insight-snapshot/scripts/deployment-seed.sh scripts/deployment-seed.sh
ln -sf ~/.claude/skills/jerry-insight-snapshot/docker-compose/metricbeat-ech.yml docker-compose/metricbeat-ech.yml
ln -sf ~/.claude/skills/jerry-insight-snapshot/docker-compose/metricbeat-ccm.yml docker-compose/metricbeat-ccm.yml
```

`ccm-seed.sh`, `deployment-seed.sh` and `metricbeat-ccm.yml` already exist as tracked files in the repo — the symlink
overwrites them in the working tree, so `git status` will show them as modified. This is intentional personal tooling,
never meant for a PR: **never `git add` or commit these paths.** `e2e-up.sh`, `e2e-metricbeat.sh` and
`metricbeat-ech.yml` are new, so they just show up untracked.

If a fresh `autoops-services` clone is needed, do this setup immediately after cloning, before step §2.

## Rules

1. **Ask once, before §2** — `e2e-up.sh` wipes all local Docker data. After that, don't ask anything until the event has
   fired or you've stopped, unless the skill marks a step **ASK THE USER**; other questions go after §6.
2. **Three minutes per trigger attempt**, counted from metricbeat's first document. If the event hasn't appeared, stop driving the cluster and diagnose (§4).
3. **Read logs before polling.** The backend log (`$OUT_DIR/backend.log`) shows what arrived and what fired.
4. **Real path first; mock only when it's too hard** (§4).
5. **Never open a browser.** Hand the user links; confirm through the API.
6. **Resource ceiling.** Before giving a container more than 2 CPUs or 3 GiB of memory, or writing more than 1 GiB of
   data, look for another way to trigger the event. If there is none, **ASK THE USER**:
   give it the resources, or mock it (§4).

## 1. Read the spec

Read `autoops-insights/generated/impl/<component>/<key>_spec.md`:

- **Event metadata** `Tags`: pick `KIND` (§2).
- **Description**, **Behavioral verification scenarios**: the fire condition and scenarios to replay.
- **Customization**: the threshold default and path (wins over the Description).
- **Actions** `Inclusion`: the cluster state each action needs to show.
- **Context Variables**: to check the rendered event.

Work out how to trigger the event from the spec alone. NEVER read the Java source, except as the last resort in §4.

## 2. Start the stack

| `deployment:*` tags | `KIND` |
|---|---|
| includes `deployment:hosted` | `ech` |
| only `deployment:self-managed-ccm` | `ccm` |
| `deployment:serverless` | not scripted — fall back to `make serverless-local`/`make serverless-seed` (`SERVERLESS_RESOURCE_ID`/`SERVERLESS_RESOURCE_TYPE`) (untested with this skill) |

```bash
KIND=<kind> scripts/e2e-up.sh                                              # add SKIP_BUILD=1 if already built
screen -dm bash -c 'KIND=<kind> scripts/e2e-metricbeat.sh > /tmp/autoops-e2e-<kind>/metricbeat.log 2>&1'
```

Wait for the metricbeat process (not just the screen session) before expecting documents; the first
build can take minutes. Give the user the `UI:` link `e2e-up.sh` printed.

## 3. Trigger it for real

Drive the monitored cluster (`es-customer`, `es-customer-2`, `es-customer-3`; REST at `http://localhost:9210`) like a
customer, ONLY with REST calls and `docker` commands. Never touch the AutoOps side (`db`, `kafka`, `es`, `es2`, `es3`, `kibana`).
Node-start settings (heap, roles, static settings, extra nodes) go in a `COMPOSE_OVERRIDE` file passed to `e2e-up.sh`.

What each `KIND` may do:

- **`ccm`**: REST calls (anything you'd send from Dev Tools) and any `docker` command; the customer owns the nodes.
- **`ech`**: REST calls, and only `docker` commands that copy what Elastic Cloud itself does.
  - *Allowed, for example:* a node failing or being replaced (`docker stop`); a resize (more memory and the heap
    Cloud would set for that size).
  - *Not allowed, for example:* picking your own heap, or setting `bootstrap.memory_lock`, `path.data`, or static
    settings outside Cloud's user-settings allowlist. Hosted customers can't.

How to trigger it:

- **Lower the threshold** through the event's customization (`POST /analyzer/customize/<EVENT_KEY>` on the gateway) rather than growing the problem.
- **Keep operations in progress** (recovery, snapshot, merge) until sampled: throttle them, with random data so compression can't speed them up.
- Settings arrive within 1m; templates only at metricbeat start — restart metricbeat after changing a template.

Common triggering pitfalls (autoops-insights spec usually covers already, but to speed you up):

- Keep the condition **continuously true** while the agent polls; an event may need several samples.

## 4. Mock gate

If the spec already shows the real path is too hard (see **Mocking** below), go straight to the mock.

Reading the Java source is a **last resort**. Do it ONLY when all of these hold: rule 2's time is up, the cluster matches the spec's Description, and you've run out of spec-based ways to trigger it. Then read
the producing Indicator and Analyzer (event key → classes in
`analyzer-event-management/references/analyzer-analysis-report.md` §4), warn the user about anything they do that the
spec doesn't say (the code may be implemented wrong), and find the broken link, in order:

1. **Customer ES**: query the exact field and shape the indicator reads.
2. **Agent**: run the metricset's exact request (from `../beats` `x-pack/metricbeat/module/autoops_es`); hardcoded filters drop states silently.
3. **Indexer**: no errors for that metricset in the backend log.
4. **AutoOps ES**: the document is stored, with the field.
5. **Indicator**: its log lines show the indication.
6. **Analyzer**: an open indication with no analysis means the analyzer's own conditions block it; a mock can't fix that.

**Broken link.** If one of these steps is broken, it's a bug: stop and **ASK THE USER** how to proceed.

**Mocking.** Mock only when the real path is too hard even after lowering the threshold: a long wait, or more than
rule 6 allows and the user chose the mock. Tell the user you did. Mock only by changing numbers in a real agent document, never strings or new fields; record
each changed value and re-insert on the agent's period.

## 5. Confirm

1. Backend log shows the indication.
2. Postgres has the open analysis row with recommendations.
3. The API the UI calls (resolve from the resource class; send the insecure principal headers — an
   unauthenticated call returns empty). Sanity-check empty results against a known-open event.
4. Every string in the event (title, description, context variables, recommendation text) is non-empty, and every
   number is non-zero. A zero needs a good reason; otherwise suspect a metric that wasn't captured (§4).
5. Every recommendation in the spec's Actions shows. When their `Inclusion` conditions can't all hold at once,
   find the cluster state that shows the most recommendations at the same time.
6. Give the user `<UI link>?eventTypes=<EVENT_KEY>&eventId=<analysisId>`.

## 6. Output

Print in the reply. One step per Dev Tools request or `docker` command after the standard stack:

````markdown
### `<EVENT_KEY>` (<event title>)

**<Triggered for real | Triggered with a mock>**

1. <One sentence.>

   ```
   <command or request>
   ```

**Why it was mocked:** <only when mocked: why, and each number changed.>
````

After the steps: a **warning** for anything the source does that the spec doesn't say (if read; the code may be
wrong), bugs to file, spec-vs-render differences, any zero value and its reason, any recommendation that couldn't be
shown and why, and cleanup still held.

## 7. Traps

- **Boot-time caches:** Postgres rows written directly need a backend restart.
- **Recreated `es-customer` containers** change the cluster UUID; the cached lookup keeps the old one and every event disappears. Restart the backend.
- **Stopping:** use the `kill -- -<pid>` lines `e2e-up.sh` printed. `screen -X quit` leaves metricbeat running — kill its pid. Check ports 5540/5580/5173 are free before restarting.
- **Infra edits:** track and offer to revert any `docker-compose` or config change — remember the symlinks from §0 will
  make `ccm-seed.sh`, `deployment-seed.sh` and `metricbeat-ccm.yml` show as modified; that's expected, not a stray edit.

## 8. Export the fixture

While the event is still open, export what the analyzer read to
`analyzer/service/src/test/resources/snapshots/<EventName>SnapshotITest.ndjson`:

1. From AutoOps ES (`http://localhost:9200`), export one agent sample (the latest transaction of each metricset) as
   bulk NDJSON, like the existing snapshot fixtures.
2. Replace real values with placeholders: account id → `{{accountId}}`; cluster UUID and resource id →
   `{{clusterId}}`; timestamps → `{{isoTimestamp}}` (`{{epochTimestamp}}` for epoch fields).
3. Remove secrets, such as `autoops_es.token`.
   Keep a copy of this full file: it is known to trigger the event.
4. Add `<EventName>SnapshotITest extends SnapshotIntegrationTest`, modelled on the existing ones
   (override `resourceType()` for `ccm`). Apply any customization you used in §3, then `performAnalysisRound()`, and assert:
   - the open analyses of `<EVENT_KEY>`: how many, and for which node or index;
   - every context variable equals the value §5 showed;
   - the actions, in order, match §5, with no `{{` left in titles or descriptions.

   Run `mvn test -pl analyzer/service -Dtest=<EventName>SnapshotITest`; it must pass on the full file.
5. Shrink it in a loop: delete one document (or one metricset's documents), re-run the ITest, and keep the cut only if
   it still passes. Stop when no document can be deleted. Only delete; never change a value.
