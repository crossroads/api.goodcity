# Cutover runbook: api.goodcity on Ubuntu 26.04 + PostgreSQL 18

Branch: `upgrade/ruby-3.4-rails-8.1` (Ruby 3.4.13, Rails 8.1.4.1). Companion to
[ruby-3.4-rails-8.1.md](ruby-3.4-rails-8.1.md), which explains *why* each change was made.

This runbook assumes a **new host** (Ubuntu 26.04, PostgreSQL 18, fresh Redis), with the
current production VM (Ruby 2.7.3 / Rails 6.1 / PostgreSQL 9.4) left untouched until the new
one is accepted. Nothing in this branch needs a database migration: the schema version is
unchanged (`20261009033844`). The data moves by dump and restore.

> Production deploys still happen only through CircleCI from `live` (see the workspace
> CLAUDE.md). Nothing here should be run by hand against production by an automated agent.

---

## 0. Decide before the window

| Decision | Recommendation |
|---|---|
| App server | Passenger (current) or Puma under systemd. The uncommitted `config/deploy.rb` change on master moves restarts to `systemctl reload-or-restart puma`; merge it with this branch's one-line `rvm_ruby_version` change. |
| Ruby manager on the new VM | `config/deploy.rb`, `config/systemd/sidekiq-*.service` and `script/sidekiq_stats.rb` assume rvm at `/home/deployer/.rvm` with Ruby 3.4.13. Adjust if the new VM uses something else (`config/deploy/vm-az-goodcity-staging.rb` is untracked on master). |
| Redis | Any Redis ≥ 5 or Valkey. The app now forces RESP2 (`protocol: 2`), so server version does not change reply types. CI uses Redis 8.8. |
| Rollback | After the new system takes writes, going back to PostgreSQL 9.4 needs a manual data export (a PG 18 dump cannot be restored into 9.4). Treat the smoke test (step 6) as the go/no-go point, **before** DNS moves. |

## 1. Build the host

```bash
# System packages (Ubuntu 26.04)
sudo apt update
sudo apt install -y build-essential git curl libssl-dev libyaml-dev zlib1g-dev libffi-dev \
  libreadline-dev libgmp-dev libpq-dev pkg-config rustc     # rustc => Ruby built with YJIT
sudo apt install -y postgresql-18 postgresql-client-18 postgresql-contrib   # or the PGDG repo
sudo apt install -y redis-server                                           # or valkey

# Ruby 3.4.13 with YJIT (rails 8.1 load_defaults turns YJIT on in production when available)
rvm install 3.4.13            # check: ruby --yjit -e 'p RubyVM::YJIT.enabled?'  => true
gem install bundler:2.6.9     # matches BUNDLED WITH in Gemfile.lock
```

Notes:
- If Ruby is built **without** rustc, Rails silently runs without YJIT. That's fine, just slower.
  With YJIT, expect roughly 10–20 % more memory per process; size Puma workers accordingly.
- `libyaml-dev` is required: Bundler compiles `psych` 5.5.
- OpenSSL 3 from Ubuntu is fine (the `openssl` 4 gem and `net-ssh` 8 build against it).

## 2. Configuration (`shared/.env`, `shared/config/database.yml`)

Copy `.env` from the old host, then check:

- [ ] **Every key in `.env.sample` is present**; `config/initializers/_env_check.rb` refuses to boot otherwise.
- [ ] **`SECRET_KEY_BASE` is set and non-empty.** Since Rails 7.2 deployed environments read it
      only from `ENV`/credentials; `config/secrets.yml` is no longer a fallback.
- [ ] **`JWT_HMAC_SHA_ALGO` is one of HS256/HS384/HS512** (jwt 3 removed `HS512256`). Same for
      `HASURA_JWT_HMAC_SHA_ALGO`.
- [ ] `REDIS_URL` points at the new Redis.
- [ ] `config/secrets.yml` is unchanged and still read (as `Rails.configuration.x.secrets`), so
      every `ENV` key it references must still be set.
- [ ] New Relic: `newrelic_rpm` 10 has **no Capistrano deployment recipe** any more (removed from
      `Capfile`). Use New Relic Change Tracking if deployment markers are wanted. Background-job
      metric names changed, so check dashboards and alerts.

## 3. Database: PostgreSQL 9.4 → 18 by dump and restore

Use the **PostgreSQL 18 client tools** for both steps. PG 18's `pg_dump` reads servers back to
9.2; check `pg_dump --help` on the new host if in doubt.

```bash
# 3.1  On the new host: role and empty database (SCRAM is the PG 18 default; md5 is deprecated)
sudo -u postgres psql -c "CREATE ROLE goodcity LOGIN PASSWORD '<new password>';"
sudo -u postgres createdb -O goodcity goodcity_server_production
sudo -u postgres psql -d goodcity_server_production -c "CREATE EXTENSION IF NOT EXISTS pg_trgm;"
sudo -u postgres psql -d goodcity_server_production -c "CREATE EXTENSION IF NOT EXISTS btree_gin;"

# 3.2  Maintenance window starts: stop writes on the OLD host (step 4 below first!), then dump
pg_dump --host=<old-db-host> --username=<old-user> --dbname=goodcity_server_production \
        --format=custom --compress=9 --no-owner --no-acl --file=goodcity-$(date +%F).dump

# 3.3  Restore on the new host
pg_restore --jobs=4 --no-owner --role=goodcity \
           --dbname=goodcity_server_production goodcity-$(date +%F).dump
# Extension "already exists" notices are expected.

# 3.4  Fresh planner statistics (pg_restore does not carry them)
vacuumdb --analyze-in-stages --dbname=goodcity_server_production
```

The restore rebuilds every index, which also covers the glibc collation change between the
old OS and Ubuntu 26.04. No separate `REINDEX` is needed after a dump and restore. (It *would*
be needed after `pg_upgrade` across OS versions.)

### 3.5 Verify the restored database

```sql
-- Latest migration; must be 20261009033844
SELECT max(version) FROM schema_migrations;

-- Every datetime column must be timestamptz. The app now relies on Rails' native
-- datetime_type = :timestamptz instead of the old adapter monkey patch.
SELECT format_type(a.atttypid, a.atttypmod) AS type, count(*)
FROM pg_attribute a JOIN pg_class c ON c.oid = a.attrelid
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public' AND c.relkind = 'r' AND a.attnum > 0 AND NOT a.attisdropped
  AND format_type(a.atttypid, a.atttypmod) LIKE 'timestamp%'
GROUP BY 1;
-- Expected: only "timestamp(6) with time zone" (184 columns in the test schema).
-- A plain "timestamp without time zone" row means production differs from schema.rb: stop and review.

-- Extensions
SELECT extname, extversion FROM pg_extension ORDER BY 1;   -- btree_gin, pg_trgm, plpgsql

-- Reporting views (raw SQL, not managed by migrations) came across in the dump
SELECT viewname FROM pg_views WHERE schemaname = 'public' ORDER BY 1;
-- Expect inventory_station_lookup, outgoing_packages, nested_paths (if it existed before).
-- If one is missing, apply it from lib/pg_views/*.sql or db/views/*.sql.

-- Spot-check row counts against the old database
SELECT 'offers', count(*) FROM offers UNION ALL SELECT 'orders', count(*) FROM orders
UNION ALL SELECT 'packages', count(*) FROM packages
UNION ALL SELECT 'packages_inventories', count(*) FROM packages_inventories
UNION ALL SELECT 'versions', count(*) FROM versions;
```

Then run the ledger and integrity checks (read-only):

```bash
RAILS_ENV=production bundle exec rake health_checks:list
RAILS_ENV=production bundle exec rake health_checks:run_all
```

Compare with the same run on the old host just before the dump. Any new failure is a migration problem.

## 4. Redis and Sidekiq: drain, don't copy

**Sidekiq and the Rails cache share the same `REDIS_URL` database, and the cache has no
namespace.** On that database `Rails.cache.clear` runs `FLUSHDB`, which also deletes every
queued, scheduled and retrying job. Never run it on a live host.

On the **old** host, before the dump (3.2):

1. Put the apps into maintenance, or block writes at the proxy.
2. Let Sidekiq finish: in the Sidekiq Web UI (`docker-sidekiq-web`) wait until the Enqueued,
   Scheduled and Retries counts reach 0. The `mailers` queue matters most (OTP emails).
   `PollGogovanOrderStatusJob` re-enqueues itself while GoGoVan orders are active. Note any
   active GoGoVan bookings and re-enqueue their polling on the new host if needed.
3. Stop Sidekiq (`sudo systemctl stop sidekiq-production`).

Do **not** copy the old Redis data. The cache format changed (Rails cache format 7.1 and SHA256
digests), and the in-flight call-routing keys for Twilio expire on their own. The new Redis
starts empty.

## 5. Deploy the application to the new host

Through the normal pipeline (CircleCI → Capistrano) once `deploy/*.rb` targets the new host.
Deploy-relevant changes in this branch:

- `config/deploy.rb`: `rvm_ruby_version` 3.4.13; Capistrano `~> 3.20`; New Relic recipe removed.
  The `pg:config` task still points at `/usr/pgsql-9.4/bin/pg_config`. It is not hooked into
  any flow; ignore or delete it.
- `config/systemd/sidekiq-{production,staging}.service`: `rvm 3.4.13`. Re-install and reload:
  `sudo systemctl daemon-reload && sudo systemctl enable --now sidekiq-production`.
- Cron: `whenever/capistrano` writes the crontab on deploy. Confirm the weekly
  `goodcity:import_swd_organisations` entry with `crontab -l -u deployer`, and make sure the old
  host's crontab is removed so the import doesn't run twice.

## 6. Smoke test (go/no-go, before DNS)

Point a test client at the new host by IP or hosts entry:

- [ ] `GET /api/docs` renders (apipie) and `GET /api/v1/districts` returns JSON.
- [ ] Login: `POST /api/v1/auth/send_pin` with the App Store reviewer number, then `verify`.
      The JWT is accepted by a follow-up request.
- [ ] Live updates: change an offer in admin and see it arrive in another client
      (`SocketioSendJob` → socket.io-webservice).
- [ ] Sidekiq: jobs move through `push_updates`, `mailers` and `default` (Web UI).
- [ ] Email: trigger a PIN by email; the ACS SMTP interceptor delivers it.
- [ ] Cloudinary: `GET /api/v1/images/generate_signature` returns a signature.
- [ ] Twilio: an inbound webhook validates its signature (`validate_twilio_request`).
- [ ] Stock app: save a stocktake count (exercises `StocktakeRevision` updates with read-only ids).
- [ ] Browse app: checkout creates an order with a new, unique `GC-nnnnn` code.
- [ ] Book a delivery on a public holiday: it must be refused (the date check now uses the Hong Kong date).
- [ ] `rake health_checks:run_all` matches the pre-cutover run.

## 7. After go-live

- Watch Sentry. The `before_send` hook was rewritten for sentry-ruby 7, so check that errors
  actually arrive (an exception from a staging rake task is a quick check).
- Watch memory (YJIT) and New Relic transaction names.
- Keep the old VM and its database read-only for an agreed period, then decommission it.
