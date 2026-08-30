# What changed

## 1. MySQL -> PostgreSQL (application-code/app-tier)
- `DbConfig.js`: now reads all connection settings from environment variables
  (no hardcoded credentials) and defaults `DB_SSL` to true.
- `TransactionService.js`: replaced `mysql2` with `pg` (node-postgres) using a
  connection `Pool`. All queries were rewritten as **parameterized queries**
  (`$1`, `$2`, ...) instead of string-interpolated SQL -- the original code
  built queries like `` `SELECT * FROM transactions WHERE id = ${id}` ``,
  which is a SQL injection vulnerability. That's fixed now.
- `package.json`: swapped the `mysql2` dependency for `pg`, removed the stale
  lockfile (run `npm install` to regenerate it), added `jest`/`supertest`
  dev dependencies and real `test` / `test:unit` / `test:integration` scripts.
- Added `schema.postgresql.sql` -- the Postgres equivalent of the `transactions`
  table (uses `SERIAL` for the auto-increment id, `NUMERIC` for currency).
- Added `__tests__/unit` and `__tests__/integration` with working examples the
  Jenkins pipeline actually runs.

## 2. Docker
- Added a secure, multi-stage `Dockerfile` for **app-tier** (Alpine base,
  runs as a non-root user, only production deps in the final image, has a
  `HEALTHCHECK`).
- Added a secure, multi-stage `Dockerfile` for **web-tier** (Vite/CRA build
  stage, served by `nginxinc/nginx-unprivileged` so nginx doesn't run as
  root, listens on 8080 instead of 80).
- Added `nginx.docker.conf` for the containerized web-tier (the original
  `nginx.conf` targets the EC2-based deployment from the workshop and was
  left untouched).
- Added `docker-compose.yml` for local dev only (not used by CI).

## 3. Jenkins pipeline (`Jenkinsfile`, repo root)
See PIPELINE.md for the full breakdown of what it does and what to configure
before running it.
