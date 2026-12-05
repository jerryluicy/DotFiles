# elastic/autoops-services

Rules and facts that apply only in elastic/autoops-services (any checkout: `autoops-services`, `autoops-services-2`, ...). Do not apply them in other repos.

## Endpoint references
- Only in chat replies to me (not in PRs, issues, commits or files): whenever you mention an endpoint, prefix it with its service in square brackets, then the rest of the endpoint, e.g. `[user-management] POST accounts/deployments/update`.

## Structured-log keys
- The first argument of `addKeyValue(...)` is snake_case, matching the `LogConstants` names (`account_id`, `cluster_id`, `resource_id`). Never camelCase (`settingName` -> `setting_name`). Prefer an existing `LogConstants` constant; if none fits, use a snake_case literal. When touching a log call, rename a camelCase key only if the user asks, and flag the rename if other code or a test reads the key.

## `usermanagement.account_cluster` keys
- The primary key is `(account_id, "cluster")`. `resource_id` is not part of it.
- History: `V202508070000000001__account_cluster_change_pk.sql` set it to `(account_id, "cluster", resource_id)`, and `V202508070000000002__account_cluster_revert_pk.sql` reverted it to `(account_id, "cluster")` days later. Both ran.
- `resource_id` is still `NOT NULL`: adding the primary key set it, and dropping the key does not remove it. No migration sets it on purpose, so check a real database before relying on it.
- So one resource ID can have several rows, each with its own cluster ID. A cluster ID is unique per account.
- Other services cache a row by account ID plus cluster ID (`AccountIdClusterIdToAccountClusterCache`), so a metadata event refreshes one cluster ID only.
