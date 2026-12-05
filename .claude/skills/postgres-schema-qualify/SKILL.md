---
name: postgres-schema-qualify
description: Rule for any SQL given to the developer for the AutoOps / user-management Postgres. Always write the schema before the table name. Use when writing, suggesting or reviewing a Postgres query for the AutoOps databases.
---

# Postgres schema-qualify

- Schema-qualify every table in SQL you give the developer (`<schema>.<table>`), even for a one-line query.
- User-management's tables are in the `usermanagement` schema.
