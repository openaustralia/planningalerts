# AGENTS.md

This file provides guidance to AI coding agents (Claude Code, GitHub Copilot,
and others) when working with code in this repository.

## What this repository is

PlanningAlerts is a Ruby on Rails application that collects Australian local
government planning applications and emails people about the ones near an
address they care about. It also serves a public API, takes comments on
applications and forwards them to the responsible council, and runs an admin
backend for staff.

This repository is only the web application. The scrapers that actually collect
the data live in the `planningalerts-scrapers` organisation and run on
[morph.io](https://morph.io/); this app pulls their output over the morph API.
So when data looks wrong, the cause is often a scraper rather than anything
here.

Rails 7.2 on Ruby 3.3.14, PostgreSQL with PostGIS, Elasticsearch via Searchkick,
Redis, and Sidekiq. `config/application.rb` still runs `config.load_defaults 7.1`;
`config/initializers/new_framework_defaults_7_2.rb` lists the 7.2 defaults not yet
adopted. `config/initializers/message_serializer.rb` keeps reading old Marshal-signed
messages for now.

## Contributing, branches and commits

There is **no `CONTRIBUTING.md` and no pull request template in this
repository**. Both are inherited from
[`openaustralia/.github`](https://github.com/openaustralia/.github), and that is
the authority on how to work here. Read
[`.github/CONTRIBUTING.md`](https://github.com/openaustralia/.github/blob/main/.github/CONTRIBUTING.md)
there before opening anything. The parts most easily got wrong:

- Branch off `main` using [Conventional Branch](https://conventionalbranch.org/#summary)
  with the issue number: `feature/123-add-postcode-search`,
  `bugfix/890-fix-pagination`, `doc/7391-clarify-setup-steps`.
- Open the pull request as a **draft** and fill in the inherited template. Take
  it out of draft only once the checks pass. Assign it to yourself.
- Sign off every commit with the Developer Certificate of Origin
  (`git commit -s`). A human, not an agent, makes that sign-off, because it is a
  legal certification only a person can give.
- Disclose AI assistance in two places: an `Assisted-by: <agent>:<model-id>`
  trailer on each commit, alongside `Signed-off-by`, and a note in the pull
  request description. Report the model actually used, not a remembered default.

Be aware of one inconsistency: the `## Contributing` section of `README.md`
still describes an older fork-and-topic-branch flow. The org guide supersedes
it. Follow the org guide, and do not silently "fix" the README as a side effect
of unrelated work.

`.github/CODEOWNERS` requests review from `@openaustralia/team-planningalerts`.
A team without access to the repository is silently ignored by GitHub rather
than erroring, which is what [#2135](https://github.com/openaustralia/planningalerts/pull/2135)
fixed by removing a second team that held access to nothing. Do not add teams
there speculatively, and check the team really has access.

## Getting a working environment

One stack, defined in `.devcontainer/compose.yaml`, serves every way of working: `make`, plain `docker compose`
(through the root `compose.yaml`), and the dev container in VS Code, RubyMine, Codespaces or
`devcontainer up --workspace-folder .`. They all share the same containers and data.

```
make up           # everything, including the app at http://localhost:3000, once it's ready
make services-up  # everything except `web`, for running Rails on the host
make setup        # services-up, then Ruby (with mise or rbenv), gems and the database, for Rails on the host
make status       # each container's health and host ports, then where to browse and how to sign in
make logs         # follow the logs (SERVICE=<name> for one container)
make shell        # a shell in the app container, or a fresh one if it has stopped
make test         # the specs, as CI runs them (ARGS=spec/models/alert_spec.rb:42 to narrow)
make lint         # RuboCop, erb_lint and Brakeman, as CI runs them (also make typecheck)
make console      # a Rails console
make down         # stop and remove the containers, keeping the data
make clean        # also remove built images and dependencies, so the next start rebuilds; keeps the data
make clean-data   # also remove this checkout's data, for a worktree you're finished with; other projects are untouched
make clobber      # also prune unused Docker images and cache machine-wide
```

`make up` and `make services-up` return once every service passes its healthcheck. Run `make` for the full list.
A start that takes longer than `START_LIMIT` (in `.devcontainer/compose.yaml`) counts as failed, and stops loudly on purpose;
see "If the app won't start" in the README.

Everything normally runs in Docker; running Rails on the host after `make setup` is mainly for single-step
debugging in an IDE (see the README), though it can't reach Redis or Elasticsearch yet
([#2293](https://github.com/openaustralia/planningalerts/issues/2293)). The `web` container runs `bin/setup`, which installs gems and prepares the
database, before `bin/dev` starts Rails, Tailwind and Sidekiq. Plain `docker compose run web ...` commands work as
before.

On a host with GCC 15 or newer (for example Ubuntu 26.04), `bundle install` fails building `prism` 0.30.0 with
`-Werror=dangling-pointer`. `mise.toml` sets `CFLAGS=-Wno-error` for mise users; without mise, run
`CFLAGS=-Wno-error bundle install`. The Docker image (Ubuntu 22.04) and CI (Ubuntu 24.04) install fine. `prism` can't move
while the tapioca pin (see "The version pins are one interlocking constraint") holds it below 1.0, so this goes away
with [#2167](https://github.com/openaustralia/planningalerts/issues/2167).

`db/seeds.rb` creates `admin@example.com` and `jane@example.com` (a normal
person), both with the password `password` (confirm each via the mailcatcher
inbox at <http://localhost:1080>), and two authorities with one application
each: Logan City Council, whose scraper still works, and Marrickville Council,
whose scraper no longer does. Marrickville has a rough boundary and Logan has
none. Jane has two alerts: one at Marrickville Town Hall, covered by that
boundary, and one near Gundagai that no authority covers, so the uncovered
alerts admin page and API have something to show. The seeds also turn on the
`authorities_api`, `authorities_api_stats` and
`authorities_api_uncovered_alerts` Flipper flags for the admins group. The
admin role is not seeded; add it in a console with
`User.find_by(email: "admin@example.com").add_role(:admin)`.

The seeds can be run again safely: they find records by email, short name or
address and leave any that already exist alone. They refuse to run in
production.

**Every service is pinned to `platform: linux/amd64`.** This is not incidental:
Sorbet has no `linux/arm64` build ([sorbet#4119](https://github.com/sorbet/sorbet/issues/4119)),
and neither does the PostGIS image. On Apple Silicon you must switch on "Use
Rosetta for x86/amd64 emulation on Apple Silicon" in Docker Desktop or the
containers will not start. Do not "helpfully" remove those `platform` keys.

Service versions in `.devcontainer/compose.yaml` deliberately match production:
PostGIS 15-3.4, Redis 6.2.6, Elasticsearch 7.17.7. Keep them matched when you
change one.

### Developing or testing on multiple worktrees in parallel

If you're running docker from multiple project directories at the same time, you will need to

1. Have at least 2GB of free memory per worktree, more if you are running the chrome based tests.
2. Give each worktree its own project name, or they share one set of containers and data.
3. Override the default mapping to host ports so docker doesn't fail with "port is already allocated" errors.

Add a `.env` file with a project name and unused host ports that differ from the defaults in `.devcontainer/compose.yaml` and from the `.env` in other worktrees, for example:

```
COMPOSE_PROJECT_NAME=planningalerts-my-feature
WEB_PORT=3001
POSTFIX_PORT=2526
POSTGRES_PORT=15433
MAILCATCHER_PORT=1081
```

Remember to check ports are not in use by something else on your machine (`lsof -i :3001` or `ss -ltn`, depending on your OS).

Background details:
- Compose loads `.env` from the project directory for port substitution, however you start the stack. For host-side
  commands to see the same values, put `dotenv` in a gitignored `.envrc` if you use direnv, or run
  `set -a; . ./.env; set +a`. Rails on the host also needs `DB_HOST=localhost` and `DB_PORT` set to `POSTGRES_PORT`.
- The repository is bind-mounted at `/app`, so dotenv and foreman inside the container load it as well, which is how `WEB_PORT` reaches the mailer links in `config/environments/development.rb` and the API example URLs from `api_port` in `app/helpers/applications_helper.rb`.
- Use `.env` for these port settings, and for local secrets that must not be committed: `.env` is gitignored while `.env.development` is checked in. Ordinary, shareable app config goes in `.env.development`/`.env.production`.
- The project name is fixed as `planningalerts` (`name:` in `compose.yaml`) so `make` and the dev container share one stack, which is why each worktree must set its own. Compose scopes named volumes, containers and the network per project, so with that set, gems, the database, Elasticsearch, and Redis (which publish on random host ports, shown by `make status`) won't cross-contaminate between worktrees.

## Commands

CI (`.github/workflows/rubyonrails.yml`) has five gates. Run these, and
nothing less, before taking a pull request out of draft:

```sh
make test         # the RSpec suite, after resetting the test database and building Tailwind
make typecheck    # bin/rake ci:type with CI=true, Sorbet plus tapioca --verify checks
make lint         # bin/rake ci:lint, RuboCop, erb_lint, Brakeman -w2
```

`make test ARGS=spec/models/alert_spec.rb:42` narrows the specs, and `make lint ARGS=<paths>` runs only RuboCop on
those paths.

The fourth gate isn't Ruby at all: it rebuilds the Maizzle email templates and
fails if that changes anything, since Sorbet/RuboCop/RSpec never touch
`maizzle/` (see "Emails are generated, not hand-written" below). Run it with:

```sh
cd maizzle && npm ci --ignore-scripts && npm run build && test -z "$(git -C .. status --porcelain)"
```

The fifth starts a real Sidekiq worker against the production Redis version
and checks it runs a job, which the specs never do because they run jobs
inline. A worker that never picks up the job fails at the 60 second timeout:

```sh
docker compose run web sh -c 'rm -f /tmp/sidekiq-actually-ran && timeout 60 bin/sidekiq -q smoke -r ./spec/sidekiq_smoke.rb && test -f /tmp/sidekiq-actually-ran'
```

`bin/rake ci:all` looks like the obvious shortcut and is not. Its description
says "Run everything that gets run on CI", but inside `namespace :ci` there is
no `ci:test` task, so the `test` prerequisite falls through to Rails' top-level
minitest task. This repository has no `test/` directory, so that step silently
does nothing and `ci:all` never runs a single spec. Its prerequisites resolve to
`["test", "ci:type", "ci:lint"]`, which you can confirm with
`Rake::Task["ci:all"].prerequisite_tasks`.

Without make, run a subset of specs through `bin/rspec`:

```sh
docker compose run web bin/rake tailwindcss:build          # required first, see below
docker compose run web bin/rspec spec/models/alert_spec.rb
docker compose run web bin/rspec spec/models/alert_spec.rb:42
docker compose run web bin/rspec spec/features             # slow, browser-driven
```

**`bin/rspec` needs `bin/rake tailwindcss:build` first, or nearly every spec
fails on a missing asset.** The shared head partial
`app/views/application/_html_head.html.erb` calls
`stylesheet_link_tag "tailwind"`, and `app/assets/builds/tailwind.css` is
generated, gitignored, and absent from a fresh checkout. Rake builds it for you
through a chain that is easy to miss: `default` depends on `spec`, `spec`
depends on `spec:prepare`, rspec-rails' `spec:prepare` invokes `test:prepare`,
and `tailwindcss-rails` enhances `test:prepare` with `tailwindcss:build`.
Invoking `bin/rspec` directly skips that whole chain. This is why CI passes on
`bin/rake` while a bare `bin/rspec` fails.

`docker compose run web bin/guard` gives you a watcher that reruns affected
specs and RuboCop on save.

## Sorbet is not optional here

**All 158 `.rb` files in `app/` and `lib/` carry `# typed: strict`.** There are
no exceptions, so a new file without a sigil and full signatures will fail
`bin/rake ci:type`. In practice that means every new class gets
`# typed: strict`, `# frozen_string_literal: true`, `extend T::Sig`, and a
`sig` on every method, with instance variables wrapped in `T.let` at
assignment. `app/components/button_component.rb` is a representative example.
`sorbet/config` excludes `spec/`, `db/` and `vendor/`, so specs are untyped.

RBI files are managed with Shopify's tapioca. **Never use
`bundle exec srb rbi`.**

```sh
docker compose run web bin/srb                              # type check
docker compose run web bin/tapioca gem                      # gem RBIs
docker compose run web bin/tapioca dsl
docker compose run web bin/tapioca dsl --environment=test    # what CI verifies
```

`make generate-rbi` runs all three tapioca commands in that order, setting `CI=true` for the last as CI does.

`ci:type` runs `--verify` variants of all three plus `check-shims`, so
out-of-date RBIs fail CI even when the code type checks.

CI sets `CI=true`, and `config/environments/test.rb` then eager loads, so Rails
loads more classes than a normal local run. `make typecheck` sets `CI=true` for
the same reason, so use it rather than a bare `bin/rake ci:type`.

Two targets tidy the generated RBIs, and neither touches the hand-written `sorbet/rbi/shims/` or
`sorbet/rbi/todo.rbi`. `make clean-rbi` deletes only the gem RBIs for versions no longer in `Gemfile.lock`, because
tapioca leaves those behind (`PREVIEW=1` lists them without deleting). `make clobber-rbi` deletes every generated RBI
in `sorbet/rbi/gems/` and `sorbet/rbi/dsl/`, so the next tapioca run rebuilds them all.

`sorbet/config` also ignores `.claude/`, because agent worktrees nest a full
checkout inside the repository and Sorbet would otherwise load every RBI twice.
If you set up worktrees somewhere else, expect duplicate-definition errors and
add that path too.

### The version pins are one interlocking constraint

The `Gemfile` pins `zeitwerk ~> 2.6.0`, `tapioca ~> 0.15.1`, `sorbet < 6.0` and
`sorbet-runtime < 0.6`, each with a `TODO` about removing it. Treat them as a
single unit rather than four independent pins. tapioca 0.15.1 crashes on
zeitwerk >= 2.7, and tapioca 0.16 to 0.19 work with zeitwerk 2.8 but hit a
require-hooks double-load bug that breaks `bin/tapioca dsl` instead. The
combination in the `Gemfile` is the only fully clean one. Bumping any one of
them alone will break RBI generation, so do not let a routine dependency update
touch them without running `bin/rake ci:type` and reading the comments above
each pin.

The `elasticsearch` gem is pinned to `~> 7` for a different reason: it cannot
move ahead of the 7.17 server running in production.

## Architecture

Two data pipelines carry most of the value, and both are Sidekiq jobs fanned out
over 24 hours rather than run in one burst. `QueueUpJobsOverTimeService` does the
spreading, so a job that "runs daily" per `config/cron.yml` is really thousands
of jobs trickling through the day.

**Importing applications.** `QueueUpImportApplicationsJob` enqueues one
`ImportApplicationsJob` per *active* authority. `ImportApplicationsService`
queries the morph.io API for that authority's scraper output, and
`CreateOrUpdateApplicationService` writes the results.

**Sending alerts.** `QueueUpProcessAlertsJob` enqueues a `ProcessAlertJob` for
every active alert, shuffled so one authority's alerts do not all land together.
`ProcessAlertService` gathers both nearby applications and new comments for the
alert's geocoded point and sends a single `AlertMailer.alert`;
`ProcessAlertAndRecordStatsService` wraps it to record stats.

Periodic jobs are declared in `config/cron.yml` and run by `sidekiq-cron`, which
means once per cluster. Use ordinary cron only for work that must run on every
machine, and note that `config.time_zone` is `"UTC"` while every cron entry is
written in `Australia/Sydney`.

### Domain shapes worth knowing before you edit a model

- **`Application` and `ApplicationVersion`.** An `Application` is the stable
  record; its mutable detail lives in versions, ordered newest first, with
  exactly one flagged `current: true` and exposed as `current_version`. Reach
  for `current_version` rather than assuming fields sit on `Application`.
- **`Application#description` and `#address` are overridden readers.** Both
  call a normalising class method on `attributes[...]`, so the database value
  and the value you read back differ. Do not bypass them with
  `read_attribute`.
- **Spatial queries use PostGIS directly.** `Alert` reaches for
  `ST_DWithin(lonlat, ?, ?)` in raw SQL against the `lonlat` column, while
  Searchkick indexes a separate `location` hash built from `lat`/`lng`.
  `Application#search_data` explicitly deletes `:lonlat` because Elasticsearch
  cannot index the encoded geometry.
- **`Application.policy_class` returns `ApplicationsPolicy`, plural.** Pundit
  would infer `ApplicationPolicy`, which is already the name of the base policy
  class. Authorisation is Pundit for the app and `rolify` for roles.
- **`Alert` geocodes itself in a `before_validation` hook** through
  `GoogleGeocodeService`, using a credential from
  `Rails.application.credentials`. Creating an `Alert` in a spec without a
  stubbed geocoder will try to reach the network.

Service objects follow one convention consistently: a `self.call(...)` class
method that constructs the object and calls a private-ish instance `call`. Match
it in new services rather than inventing a variant.

Two independent switching systems coexist and are easy to confuse. `flipper`
(Redis-backed, with `flipper-ui` mounted) is for feature flags. `split` is for
A/B tests. Pick deliberately.

Error reporting is Sentry, following the canonical configuration in the
infrastructure repo's wiki page `operations/monitoring` (the Honeybadger transition in
[#2049](https://github.com/openaustralia/planningalerts/issues/2049) is
complete and the gem is gone).

### Front end

Views are ERB with Tailwind, and reusable markup goes in `app/components` as
ViewComponents. Two constraints on those:

- **ViewComponent is 4.12, so `initialize` must call `super()` with explicit
  empty parens.** A bare `super` forwards the component's keyword arguments to
  `ViewComponent::Base#initialize` and raises `ArgumentError`.
- Colours and sizes are validated by `case` statements that `raise` on anything
  unexpected, rather than by silently falling back. Adding a variant means
  adding a branch.

`doc/visual-design.md` holds the design intent and an inventory of every
user-facing page. `doc/principles.md` holds the product principles, and "do
less" at the top of that list is meant literally.

### Emails are generated, not hand-written

Email templates are authored in Maizzle under `maizzle/src/templates` and
compiled into the Rails tree. **Editing the compiled `.erb` is wasted work,
because the next `npm run dev` overwrites it.** The generated files are listed
in the `exclude` block of `.erb_lint.yml`, which is the reliable way to tell
which ones they are:

- `app/views/alert_mailer/alert.html.erb`
- `app/views/devise/mailer/confirmation_instructions.html.erb`
- `app/views/devise/mailer/reset_password_instructions.html.erb`
- `app/views/devise/mailer/unlock_instructions.html.erb`
- `app/views/users/activation_mailer/notify.html.erb`

To work on them, run `cd maizzle && npm run dev production` and preview at
<http://localhost:3000/rails/mailers/>. All development mail goes to mailcatcher
at <http://localhost:1080>.

### How email leaves the app

Production mail is submitted over SMTP to OAF's [Postal](https://gitlab.com/openaustralia/infrastructure/-/blob/main/docs/POSTAL.md)
server, `postal.oaf.org.au:2525`, with STARTTLS and certificate verification.
PlanningAlerts has **two** Postal mail servers, and the split matters:

- `planningalerts` carries alerts and every other transactional email. This is
  OAF's highest-volume mail and produces a steady stream of hard bounces.
- `planningalerts-comments` carries only `CommentMailer#notify_authority`, the
  comments forwarded to councils. Postal's suppression list is per mail
  server, so keeping council addresses off the server that alert bounces land
  on means a council can never be silently suppressed by alert traffic
  ([infrastructure ADR 0003](https://gitlab.com/openaustralia/infrastructure/-/blob/main/docs/adr/0003-planningalerts-gets-two-postal-mail-servers.md)).

`CommentMailer` selects its server with `delivery_method_options: { mail_server:
:planningalerts_comments }`; everything else takes the default. The credentials
live under `postal.smtp.planningalerts.*` and
`postal.smtp.planningalerts_comments.*` in the production credentials.

The cutover from Cuttlefish is in progress
([#2234](https://github.com/openaustralia/planningalerts/issues/2234)). Which
system an email goes to is decided per delivery by the `postal_smtp` Flipper
flag in `app/lib/postal_or_cuttlefish_smtp.rb`, registered as the production
delivery method in `config/environments/production.rb`. Off means Cuttlefish.
There is no actor at send time, so only the boolean and `percentage_of_time`
gates apply. The flag, the delivery class and the `cuttlefish.*` credentials
(apart from `webhook_key`, now unused) go in
[#2346](https://github.com/openaustralia/planningalerts/issues/2346). The
`/cuttlefish/event` webhook, `CuttlefishController`
([#2236](https://github.com/openaustralia/planningalerts/issues/2236)) and the
`X-Cuttlefish-*` headers
([#2235](https://github.com/openaustralia/planningalerts/issues/2235)) are
already gone. If the flag is turned back off, Cuttlefish will inline CSS again
(stripping media queries), comments to councils lose the deny-list bypass, and
nothing records delivery events for that mail.

Delivery events come back as webhooks. Postal signs each `POST /postal/event`
with a key published at its JWKS URL (`config.x.postal_jwks_url`), and
`PostalController` verifies that before recording `last_delivered_at`,
unsubscribing alerts on `MessageDeliveryFailed`/`MessageBounced`, and posting to
Slack when a comment to a council fails or is held. Mailers tag outgoing mail
with `X-Postal-Tag: alert-<id>` or `comment-<id>` so events map back to records.

## The test harness makes some decisions for you

`spec/spec_helper.rb` configures several things globally that change how specs
behave, and each one has bitten someone:

- **`Sidekiq::Testing.inline!`** means enqueuing a job runs it immediately.
  Specs that expect asynchrony will not see it.
- **`Searchkick.disable_callbacks`** avoids needing Elasticsearch locally, so
  nothing is indexed. Search behaviour cannot be asserted through the normal
  path.
- **`Rack::Attack.enabled = false`**, because specs log in often enough to trip
  throttling. Rate limiting cannot be tested as configured.
- **VCR records with `record: :new_episodes`.** A spec that makes an
  unmatched request appends to the cassette in
  `spec/fixtures/vcr_cassettes` and passes. Check `git diff` on cassettes
  before committing, because a silently grown cassette usually means a real
  request escaped.
- **Flipper uses a pstore adapter** at `tmp/flipper.pstore`, deleted before
  every example, chosen over the in-memory adapter so flags survive into
  Capybara `js: true` specs.
- `ActionMailer::Base.deliveries` is cleared before every example as a
  workaround for feature specs not clearing it properly.

Feature specs run headless Selenium and additionally assert accessibility with
axe (`axe-core-rspec`) and take Percy visual snapshots. Percy needs
`PERCY_TOKEN`, which CI supplies; locally the snapshot calls are inert. Factories
are FactoryBot, all declared in a single `spec/factories.rb`.

## Linting quirks

RuboCop is the authority on style; do not apply personal preferences over it.
Some settings in `.rubocop.yml` exist for reasons worth knowing:

- **`Naming/BlockForwarding: explicit`** is deliberately enabled because Ruby's
  anonymous block forwarding is not compatible with Sorbet. Write `&block`.
- Double-quoted strings are enforced, including in multi-line strings.
- `Layout/LineLength` and the whole `Metrics/*` family are disabled, with
  `TODO`s about re-enabling. Long methods are not a lint failure, which is not
  the same as being encouraged.
- `bin/*`, `config/*`, `db/migrate/*`, `vendor/**/*` and `maizzle/**/*` are
  excluded entirely, so `config/application.rb` is `# typed: false` and
  unformatted on purpose.
- **`NewCops: enable`** switches on new cops as soon as RuboCop or a plugin adds
  them, so an upgrade can fail lint. Fix the offences as part of that upgrade.
  Only suggest disabling a cop for a legitimate reason, never just to make
  lint pass.

`bin/erb_lint --lint-all` covers ERB and excludes the Maizzle-generated files
above plus the overridden administrate templates under
`app/views/admin/application/`, which are kept close to upstream deliberately.

Brakeman runs as `-q -w2` with agreed exceptions recorded in
`config/brakeman.ignore`. Add to that file with `brakeman -I` rather than
lowering the warning level.

## Deployment

Capistrano, from `main`, to two EC2 web servers:

```sh
bundle exec cap production deploy
bundle exec cap staging --set branch=my-branch deploy
```

Deploys record a release in Sentry through a Capistrano hook that shells out to
the Sentry CLI on your machine (`sentry`, or the legacy `sentry-cli`). The
committed `.sentryclirc` holds only non-secret defaults; **credentials come
from `sentry auth` (v4) or `~/.sentryclirc` (v3) and must never be
committed.** A missing or unauthenticated CLI prints a warning and skips the
release rather than failing the deploy, so a quiet deploy is not proof it
worked.

The Ruby upgrade runbook in `README.md` is explicitly marked out of date; it
predates the current blue/green setup. Treat it as history.

## Things that reference each other

Nothing checks these for you, so keep them consistent by hand:

- Service versions appear in both `.devcontainer/compose.yaml` and
  `.github/workflows/rubyonrails.yml`, and both claim to match production.
  Changing one means changing the other.
- The four Sorbet-related pins in the `Gemfile` described above.
- Maizzle sources, their compiled `.erb` output, and the `exclude` list in
  `.erb_lint.yml`.
- The Postgres password in `.devcontainer/compose.yaml` and `config/database.yml`.
- The Ruby version. `.ruby-version` is the source: the `Gemfile` reads it with `ruby file: ".ruby-version"`, so
  Bundler refuses any other Ruby and records it in `Gemfile.lock`, and mise and CI read it too. Two other places
  keep their own copy: `ARG RUBY_VERSION` in `.devcontainer/Dockerfile` (a mismatch fails `bundle install` in the
  image build), and the version named near the top of this file. The Dockerfile's `RUBY_BUILD_VERSION` must be a
  ruby-build release new enough to have a recipe for that Ruby, or the build fails with "definition not found", so
  move it forward when you move Ruby.
- `.ruby-version` and the Ruby actually installed on the servers, which is
  managed from the separate `oaf/infrastructure` Ansible repository you probably
  cannot see from here. Treat the mechanism described in `README.md` as history
  rather than instructions, since that runbook predates the current blue/green
  deploy; confirm how Ruby versions reach the servers today before relying on
  it.

## Conventions specific to this org

- **Non-partisan, strictly.** Nothing in the codebase or in user-facing copy
  should imply endorsement or criticism of any party, candidate or position.
  Report what the data says and let people draw conclusions.
- Australian English throughout, in code, copy and comments.
- No em dashes. Use a hyphen, a comma or a full stop.
- Say "people", not "users" or "citizens", in anything a person will read.
- Never invent a figure, quote, citation or URL, in code, comments or copy.
- Follow the Australian Privacy Principles. Use fictional placeholders in
  examples, factories and fixtures, never real personal details. This codebase
  holds real names, email addresses and comments from members of the public;
  `doc/data_retention_policy.md` sets out what is kept and for how long, and
  `doc/using_production_data_locally.md` covers working with a production dump.
- Match the existing spelling of the product rather than normalising it. This
  codebase and the site render it as "PlanningAlerts", one word, while OAF's
  org-level style guide writes the service as "Planning Alerts". Follow what
  the surrounding file already does and leave the discrepancy alone; renaming
  it is a deliberate content decision, not a tidy-up.
- Do not invent variations on the names of OAF's other services. They are Right
  to Know, They Vote for You, OpenAustralia.org.au and morph.io.

## Agent skills

### Issue tracker

Issues are tracked in GitHub Issues for `openaustralia/planningalerts` (via `gh`). See `docs/agents/issue-tracker.md`.

### Triage labels

Default five-label vocabulary (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`). See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `GLOSSARY.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.
