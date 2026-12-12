# Upgrade report: Ruby 2.7.3 / Rails 6.1 → Ruby 3.4.13 / Rails 8.1.4.1

Branch `upgrade/ruby-3.4-rails-8.1`, cut from `master` at `0fd38abc7`. **Not pushed.**
Cutover steps for the new Ubuntu 26.04 / PostgreSQL 18 host are in
[cutover-ubuntu-26-postgresql-18.md](cutover-ubuntu-26-postgresql-18.md).

## Result

| | master | this branch |
|---|---|---|
| Ruby | 2.7.3 | **3.4.13** (Bundler 4.1.1) |
| Rails | 6.1.7.10, no `load_defaults` (5.0-era behaviour) | **8.1.4.1**, `load_defaults 8.1` |
| Autoloader | classic | Zeitwerk (`zeitwerk:check` clean) |
| CI | cimg/ruby 2.7.3, PostgreSQL 9.6, Redis 6.0, `db:migrate` | cimg/ruby 3.4.13, **PostgreSQL 18.7**, Redis 8.8, `db:schema:load` |
| Tests (PostgreSQL 18.7) | cucumber 21/21, rspec 3563 / 0 | cucumber 21/21, rspec **3573 / 0** (see "Verification") |

Every phase was verified with the same CI-equivalent run: replay all migrations into a scratch
database, build the test database with `db:schema:load`, run Cucumber, then the full RSpec suite.
Each step also passed `zeitwerk:check` and a production-mode eager boot.

## Path taken

Ruby 3.4 needs Rails ≥ 7.2, so Ruby and Rails were interleaved; every intermediate pair is a
supported combination:

```
Ruby 3.0.7 → Rails 6.1 defaults → Rails 7.0.10 (+defaults) → Ruby 3.1.7 → Ruby 3.2.4
→ Rails 7.1.6 (+defaults) → Ruby 3.3.12 → Rails 7.2.4 (+defaults) → Ruby 3.4.13
→ Rails 8.0.5.2 (+defaults) → Rails 8.1.4.1 (+defaults)
```

Each Ruby or Rails step, each `load_defaults` step and each "update all gems" pass is its own
commit (`git log --reverse master..`), with the reasoning in the commit message.

## Changes that matter at runtime

### Bugs the upgrade would have introduced (caught and fixed)

1. **Order codes would collide (Rails 7.2).** `where("SUBSTRING(orders.code, ?) ~ …", 4)` now
   sends `4` as an untyped bind parameter. PostgreSQL then picks the *regex* form
   `substring(text, pattern)`, MAX() returns NULL, and every new order gets `GC-00001` again
   ("Code has already been taken"; checkout fails). Fixed by interpolating the integer start.
   All other `?` placeholders were audited; they compare against typed columns.
2. **A stocktake could close without applying its counts (Rails 7.1).** `find_each` on an
   association that was already loaded, even while empty, now iterates the cached records.
   `StocktakeProcessor` now reads revisions straight from the database.
3. **Every stocktake count from the stock app would fail (Rails 7.1 default).**
   `raise_on_assign_to_attr_readonly` raises when Ember Data re-sends the read-only
   `package_id`/`stocktake_id`. That one default is kept off; regression specs added.
4. **Job arguments (personal data) would reach the job log (Rails 7.0).** The old filter patched
   a class Rails renamed. It is replaced by `log_arguments = false`.
5. **Sentry would silently drop every error (sentry-ruby ≥ 6).** `before_send` returned a Hash.
   Rewritten to scrub the event in place and return it. Rails structured logs are kept off
   Sentry. The old hook also blanked the exception message itself; it no longer does.
6. **Production boot crashes from the pinned apipie-rails 0.5.19:** rdoc 8 (pinned `< 8`) and
   Rack 3.1's removal of `Rack::File` (pinned `rack ~> 2.2`). See "Deliberately held back".
7. **A fresh `db:migrate` built timestamps without time zone (Rails 7.0).** The old adapter
   monkey patch is replaced by `datetime_type = :timestamptz`. A small prepend keeps pre-7.0
   migrations creating timestamptz. `db:schema:load` works again, so the CLAUDE.md landmine
   "db:schema:load is broken" no longer applies.
8. **The weekly SWD import would fail (Ruby 3.0):** `open(url)` → `URI.open(url)`. Several other
   Ruby 3 keyword-argument breakages were also fixed: `I18n.t` interpolation, stock gain/loss,
   the organisation-user builder, the inventory import rake task and a migration guard.

### Existing bugs fixed along the way (behaviour changes, deliberately small)

- **Holiday check used the UTC date.** The apps send `scheduledAt` as a UTC ISO timestamp
  (00:00 HKT arrives as 16:00Z the previous day), so `confirm_delivery` checked the wrong day.
  It now parses in Hong Kong time. From Ben's branch; a spec proves it.
- `register_device` with an unknown platform returned 400 with body `" "`; it now returns the
  intended message. `render nothing:`/`render text:` have been ignored since Rails 5.1.
- `GET /v2/shareables` pages in `id` order; there was no ORDER BY before. From Ben's branch.
- `Shareable#public_uid` uses `SecureRandom.uuid` (CSPRNG) instead of the `guid` gem (same format).

### Framework defaults (`load_defaults 8.1`)

All defaults adopted after checking the code each one touches, except:

| Kept | Why |
|---|---|
| `belongs_to_required_by_default = false` | About 140 associations; legacy Stockit rows have null foreign keys. Opt in per association instead. |
| `action_mailer.deliver_later_queue_name = :mailers` | `config/sidekiq.yml` runs a dedicated `mailers` queue. |
| `active_record.raise_on_assign_to_attr_readonly = false` | Stock app stocktake saves (see above). |

Adopted defaults with operational notes:
- SHA256 digests and cache format 7.1: the cache starts cold after deploy.
- `partial_inserts = false`: add a column to `ignored_columns` and deploy before a migration drops it.
- YJIT is on in production when Ruby is built with it; watch memory.
- `Regexp.timeout = 1s`: a global ReDoS guard.
- Times keep the "Hong Kong" zone name. HK has no DST, so instants are unchanged.
- Jobs are still enqueued immediately inside transactions (Rails 8 default; the 7.2 override was removed at 8.0).

`config.api_only` is **not** enabled. It would drop `Rack::MethodOverride`, Cookies and Flash.
Nothing in this repo shows whether a client tunnels PUT/DELETE through `_method`, so the
middleware stack stays as production has it. `ApplicationController` is already `ActionController::API`.

### Other structural changes
- Unused frameworks and gems removed: the ActiveStorage engine (its routes are gone too),
  sidekiq-scheduler (unconfigured; cron is `whenever`), guid, rb-readline, rake-progressbar
  (a small local `RakeProgressbar` replaces it), annotate. The original state_machine 1.2 is
  replaced by state_machines-activerecord, which has the same DSL.
- `Rails.application.secrets` (removed in 7.2): `config/secrets.yml` stays the single settings
  file, loaded as `Rails.configuration.x.secrets = config_for(:secrets)`. Verified to give the same values.
- Psych 4: `permissions_roles.yml` loaders pass `aliases: true`; a redundant `!omap` tag was
  dropped from `donor_conditions.yml`. `db:seed` was verified on a fresh database.
- redis-rb 6 defaults to RESP3. The app client and the cache store pass `protocol: 2`, keeping
  replies byte-identical and working with any Redis server.
- Platform: CI images, Dockerfile (`ruby:3.4.13-alpine`, `yaml-dev`), `deploy.rb`, the Sidekiq
  systemd units, and the `sidekiq_stats.rb` shebang all moved to Ruby 3.4.13. The PostgreSQL 9.6
  client install was dropped from CI (`schema.rb` needs no client).

## Deliberately held back (pins with Gemfile comments)

| Gem | Held at | Reason / follow-up |
|---|---|---|
| `apipie-rails` | git ref `a55d836` (0.5.19) | It validates request params **at runtime** (`validate: :implicitly`) on 51 controllers, so upgrading changes API behaviour. It forces the next two pins, emits Ruby 3.4 chilled-string warnings and a Rails 8.2 routing deprecation, and `APIPIE_RECORD=examples` hits `File.exists?`. **Top follow-up.** |
| `rack` | `~> 2.2` (2.2.26) | Required by apipie (`Rack::File`). Still security-maintained (2.2.26 released 2026-11-20); production runs 2.2 today. |
| `rdoc` | `< 8` | apipie renders descriptions while controllers load. |
| `state_machines` / `-activemodel` / `-activerecord` | 0.20 / 0.9 / 0.9 | Drives every lifecycle. 0.1xx–0.2xx is an internal rewrite and 0.300+ (released 2026-11-15..17) makes breaking changes. Same choice as Ben. Revisit when 0.3xx settles. |
| `active_model_serializers` | `~> 0.8` | The v1 wire format (unchanged from master). It emits chilled-string warnings on Ruby 3.4. |
| `sidekiq` | `< 8` | `docker-sidekiq-web` runs Sidekiq 7 (unchanged from master). |

Everything else is on its latest version allowed by those constraints, including paper_trail 17,
jwt 3, puma 8, sentry 7, newrelic 10, redis 6, with_advisory_lock 7, rspec-rails 8, cucumber 11.

## Dependency security audit

`bundle-audit check --update` (ruby-advisory-db as of 2026-11-22) reports only
**rack-protection 3.2.0**. That's the same version master runs, and it is held there by the Rack 2.2 pin:

| Advisory | Exposure here |
|---|---|
| GHSA-pf75-2v58-7mxg (High): CookieTossing can drop later sessions | **Not exposed.** CookieTossing is opt-in (`use:`), and `config/initializers/rack_protection.rb` doesn't enable it. Sessions are disabled anyway. |
| GHSA-vvhm-j6m8-64cw (Low): a missing Referer bypasses JsonCsrf, RemoteToken and RemoteReferrer | **Negligible.** JsonCsrf is on, but the API authenticates with a Bearer JWT, not ambient cookies, so a cross-site request carries no credentials. RemoteToken is excluded; RemoteReferrer is off. |

The fix (rack-protection ≥ 4.2.2) needs Rack 3, which becomes possible with the apipie upgrade (follow-up 1).

## Assumptions (please confirm)

1. **Production `JWT_HMAC_SHA_ALGO` is not `HS512256`**; jwt 3 dropped it.
2. **Production datetime columns are all `timestamp(6) with time zone`**, as `schema.rb` says.
   The runbook includes the query that checks this.
3. **No client relies on `_method` / `X-HTTP-Method-Override`** (only relevant if `api_only` is enabled later).
4. New Relic deployment markers are not essential; the Capistrano recipe is gone in newrelic 10.
5. `AuthenticationService.generate_token` keeps master's v2 JWT payload: `metadata` at the top
   level. That looks like an original bug: Ruby 2.7 folded the keywords into the payload. It was
   **preserved byte-for-byte**, not fixed, because changing it changes every v2 token.
6. `Package#set_default_values` keeps master's rule: an explicit `saleable: false` is
   overridden when the offer is saleable. Ben's branch changes this rule; it's a product decision.

## Comparison with Ben's `upgrade/rails-8.1`

Both branches end on Rails 8.1. Ben's is Ruby 3.4.9 and keeps Rails' pre-6.1 defaults (no
`load_defaults`); this one is Ruby 3.4.13 with `load_defaults 8.1`. Every one of Ben's 68 commits
was reviewed.

**Taken from Ben (credited in commit messages):** the stocktake fresh-revisions query, the order
code SUBSTRING fix (found independently; same fix), the delivery Hong Kong date parsing, stable
shareables pagination, the test-env `:test` job adapter, and the hard-coded-id spec fixes
(`user_safe_delete_job`, `print_barcode`). Also the matching choices on csv,
state_machines 0.9 and the RecordNotFound message spec. (Both branches started on Bundler 2.6.9;
this one has since moved to Bundler 4.1.1.)

**Done differently here, on purpose:**
- *Timestamps.* Ben keeps the old `NATIVE_DATABASE_TYPES` patch. On Rails 7+ that patch is
  overridden by `datetime_type`, so his `db:schema:load` builds **timestamps without time zone**,
  and his specs were relaxed to accept it. This branch uses `datetime_type = :timestamptz` and
  keeps the specs strict.
- *HKT date bucketing.* Ben's `33e08edff` (`AT TIME ZONE 'UTC' AT TIME ZONE 'Asia/Hong_Kong'`)
  is right only for timestamp-without-time-zone columns. On production's timestamptz columns it
  shifts dates by 16 hours, so holiday and slot checks would miss. **Not taken.**
- *Secrets.* Ben redefines `Application#secrets`; this branch loads `config_for(:secrets)`.
- *Flaky searches.* Ben replaces "towel" with a unique token, which no longer tests that
  unpublished packages are excluded. This branch fixes the cause (random package types, FFaker
  emails and organisation names matching the search text) and keeps the assertions.
- *Specs that weaken assertions in Ben's branch:* not taken (timestamp column types, the
  holiday lookup stub, the orders summary compared with itself, dropped length checks).
- *Not needed or not correct:* a mailer refactor premised on `ActionMailer::Base.mail` being gone
  (it still exists in 8.1); the non-transactional TRUNCATE inventory-number specs (they add
  risk); per-node CI databases; the `File.exists?` shim in `boot.rb`; Ben's
  `Token#generate(**extra)` (changes the JWT format).

**Found here, not in Ben's branch:**
- PII leaking into the job log;
- Sentry dropping every event;
- stocktake saves failing (only relevant with `load_defaults 7.1`);
- rdoc 8 and Rack 3.1 breaking apipie at boot (Ben's lock predates rdoc 8; he is on rack 2.2);
- redis-rb 6 RESP3;
- annotate silently falling back to a 2013 release (also in Ben's lock).

## Follow-ups (not done here)

1. **Upgrade apipie-rails** (review the runtime param validation), then lift the rdoc and rack pins.
   That also moves rack-protection to ≥ 4.2.2 (see "Dependency security audit").
2. **Namespace the Rails cache** (`namespace: "cache"` on `redis_cache_store`). Today
   `Rails.cache.clear` would `FLUSHDB` the database Sidekiq uses.
3. **zh-tw validation messages:** rails-i18n names the locale `zh-TW`, the app uses `zh-tw`, so
   Rails' built-in validation messages show "Translation missing" for Chinese users. This is
   already the case on master.
4. Offer search (`/api/v1/offers/search`) paginates with no ORDER BY when no `sort_column` is given.
5. Consider per-job `enqueue_after_transaction_commit = true` for jobs enqueued from model
   callbacks (`SocketioSendJob`), so a job never reads uncommitted data.
6. state_machines 0.3xx; active_model_serializers 0.8 (chilled strings on future Ruby).
7. The v2 JWT payload shape (assumption 5).
8. `User.filter_users` raises when `searchText` is blank but other filters are set (Ben fixed this; small and optional).

## Verification

Test database: PostgreSQL 18.7. Each run: migrations replayed from scratch (all pass), test
database from `db:schema:load`, then Cucumber, then RSpec.

| Step | Cucumber | RSpec |
|---|---|---|
| master baseline (Ruby 2.7.3 / Rails 6.1) | 21/21 | 3563 / 0 |
| Final (Ruby 3.4.13 / Rails 8.1.4.1, `load_defaults 8.1`) | 21/21 | 3573 / 0 (seed 24657) |

Order-dependent spec failures seen during the upgrade, from random factory data and a
Timecop leak, are fixed in `test: remove order-dependent spec failures…`. Each passed in
isolation; none came from the upgrade itself.

## Suggested CLAUDE.md updates (not edited; the workspace file is outside this repo)

- Versions: Ruby 3.4.13 / Rails 8.1 / Bundler 4.1.1; PostgreSQL 18 in CI.
- Remove the "`db:schema:load` is broken" landmine; build test databases with `db:schema:load`.
- `sidekiq-scheduler` is gone; `Rails.application.secrets` → `Rails.configuration.x.secrets`.
- The test env uses the `:test` Active Job adapter.
- Never run `Rails.cache.clear` in production (shared Redis database with Sidekiq).
