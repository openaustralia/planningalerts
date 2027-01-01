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
Redis, and Sidekiq. `config/application.rb` runs `config.load_defaults 7.2`, with a
few overrides below it (for example, YJIT stays off for now, #2380).
`config/initializers/message_serializer.rb` keeps reading old Marshal-signed
messages for now.

## Contributing, branches and commits

There is **no `CONTRIBUTING.md` and no pull request template in this
repository**. Both are inherited from
[`openaustralia/.github`](https://github.com/openaustralia/.github), and that is
the authority on branches, draft pull requests and commits. Read
[`.github/CONTRIBUTING.md`](https://github.com/openaustralia/.github/blob/main/.github/CONTRIBUTING.md)
there before opening anything. In short: branch off `main` as
`feature/123-short-name`, `bugfix/890-fix-pagination` or `doc/7391-clarify-setup-steps`
(Conventional Branch, with the issue number), open the
pull request as a draft using the inherited template, assign it to yourself, and take it out of draft only
once the checks pass. Two rules are specific to agents: a human, not an
agent, makes the Developer Certificate of Origin sign-off (`git commit -s`), and
every commit carries an `Assisted-by: <agent>:<model-id>` trailer naming the
model actually used, alongside the human's `Signed-off-by`, with the same
disclosure in the pull request description.

Repository-specific notes:

- The `## Contributing` section of `README.md` still describes an older
  fork-and-topic-branch flow. The org guide supersedes it. Do not silently "fix"
  the README as a side effect of unrelated work.
- `.github/CODEOWNERS` requests review from `@openaustralia/team-planningalerts`.
  A team without access to the repository is silently ignored by GitHub rather
  than erroring, which is what [#2135](https://github.com/openaustralia/planningalerts/pull/2135)
  fixed. Do not add teams there speculatively, and check the team really has access.

## Getting a working environment

Docker Compose first: `make up` starts everything, including the app at
<http://localhost:3000>, and `make test`, `make lint` and `make typecheck` run
the CI gates. mise (or rbenv) manages Ruby when you run Rails on the host (`make setup`).
Step-by-step setup, seed data, the GCC 15 `prism` workaround and the guide to
running several worktrees at once are in [`docs/setup.md`](docs/setup.md). Run
`make` for the full target list.

**Every service is pinned to `platform: linux/amd64`.** Sorbet and the PostGIS
image have no `linux/arm64` build, and on Apple Silicon Docker Desktop needs
"Use Rosetta for x86/amd64 emulation" switched on. Do not "helpfully" remove those
`platform` keys. Service versions in `.devcontainer/compose.yaml` deliberately
match production; keep them matched when you change one (see "Platform and
service versions" in `docs/setup.md`).

Running more than one worktree needs its own `COMPOSE_PROJECT_NAME` and its own
host ports (`WEB_PORT`, `POSTGRES_PORT`, `POSTFIX_PORT`, `MAILCATCHER_PORT`) in
a gitignored `.env`, plus about 2 GB of free memory each, or the stacks share
containers and data and fail with "port is already allocated". See "Developing
or testing on multiple worktrees in parallel" in `docs/setup.md`.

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

## Writing specs

Follow [Better Specs](https://www.betterspecs.org/) in new specs, and in the examples you change. In particular:

- Name the method in `describe`: `.finish` for a class method, `#finish` for an instance method.
- Start each `context` with "when", "with" or "without".
- Keep descriptions under 40 characters, in the present tense, without "should".
- Check one thing per example. Slow specs, such as feature specs, can check several.
- Use `subject` and `let` rather than instance variables.
- Mock only what the specs can't use, such as external services, and run this repository's own code for real.

Many older specs don't follow this yet. Leave them alone unless you're changing them anyway.

## Sorbet is not optional here

**Every `.rb` file in `app/` and `lib/` carries `# typed: strict`.** There are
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

Two Sidekiq pipelines carry most of the value: importing applications from
morph.io and sending alerts. Both fan out over 24 hours rather than run in one
burst (`QueueUpJobsOverTimeService`), so a job that "runs daily" per
`config/cron.yml` is really thousands of jobs trickling through the day. Every
cron entry is written in `Australia/Sydney` while `config.time_zone` is `"UTC"`.
The walkthrough, conventions and email delivery are in
[`docs/architecture.md`](docs/architecture.md). Error reporting is Sentry,
configured as in the infrastructure repo's wiki page `operations/monitoring`.

Documentation lives in two directories: `doc/` holds the product and policy
docs (`principles.md`, `visual-design.md`, `data_retention_policy.md`), and
`docs/` holds setup, architecture and the agent skill docs.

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

Two conventions apply across the app. Service objects use a `self.call(...)`
class method that calls an instance `call`; match it rather than inventing a
variant. Two switching systems coexist and are easy to confuse: `flipper` is for
feature flags and `split` is for A/B tests, so pick deliberately.

### Front end

Views are ERB with Tailwind, and reusable markup goes in `app/components` as
ViewComponents. Two constraints on those:

- **In a ViewComponent, `initialize` must call `super()` with explicit
  empty parens.** A bare `super` forwards the component's keyword arguments to
  `ViewComponent::Base#initialize` and raises `ArgumentError`.
- Colours and sizes are validated by `case` statements that `raise` on anything
  unexpected, rather than by silently falling back. Adding a variant means
  adding a branch.

`doc/visual-design.md` holds the design intent and `doc/principles.md` the
product principles ("do less" is meant literally).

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

Production mail goes to OAF's Postal server over SMTP, through **two** mail
servers. `CommentMailer#notify_authority` must keep using
`delivery_method_options: { mail_server: :planningalerts_comments }`, so council
addresses never share a suppression list with alert bounces. The `postal_smtp`
Flipper flag decides per delivery whether mail goes to Postal or Cuttlefish (the
cutover is in progress, [#2234](https://github.com/openaustralia/planningalerts/issues/2234)).
If that flag is turned off, Cuttlefish inlines CSS again (stripping media
queries), comments to councils lose the deny-list bypass, and nothing records
delivery events for that mail.
The flag is read in `app/lib/postal_or_cuttlefish_smtp.rb`. Delivery events
return on the signed `POST /postal/event` webhook (`PostalController`), which
maps them back to records using the `X-Postal-Tag` header the mailers set, so
change the tags and the handler together. Details and credentials are in
`docs/architecture.md`.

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

Qlty (`.qlty/qlty.toml`) runs RuboCop plus checks for the other file types. `qlty check` covers the files your branch
changes. RuboCop formats Ruby, and `.editorconfig` covers everything else. Qlty can't read `Gemfile.lock`, so when you
update RuboCop or its plugins, change the versions in `.qlty/qlty.toml` to match. CI also uploads spec coverage to Qlty.

RuboCop is the authority on style; do not apply personal preferences over it.
Some settings in `.rubocop.yml` exist for reasons worth knowing:

- **`Naming/BlockForwarding: explicit`** is deliberately enabled because Ruby's
  anonymous block forwarding is not compatible with Sorbet. Write `&block`.
- Double-quoted strings are enforced, including in multi-line strings.
- `Layout/LineLength` and the `Metrics/*` length and complexity cops are
  disabled, with notes about re-enabling them. Long methods are not a lint
  failure, which is not the same as being encouraged.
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

Capistrano, from `main`, to production, which is blue/green. `BLUE_GREEN` picks
the environment (`blue`, `green`, `active` or `idle`):

```sh
BLUE_GREEN=idle bundle exec cap production deploy     # not taking traffic
BLUE_GREEN=active bundle exec cap production deploy   # app-only change, straight to live
PRODUCTION_BRANCH=my-branch BLUE_GREEN=idle bundle exec cap production deploy
```

Deploys record a release in Sentry through a Capistrano hook that shells out to
the Sentry CLI on your machine (`sentry`, or the legacy `sentry-cli`). The
committed `.sentryclirc` holds only non-secret defaults; **credentials come
from `sentry auth` (v4) or `~/.sentryclirc` (v3) and must never be
committed.** A missing or unauthenticated CLI prints a warning and skips the
release rather than failing the deploy, so a quiet deploy is not proof it
worked.

The Ruby upgrade runbook in `docs/deployment.md` is explicitly marked out of date; it
predates the current blue/green setup. Treat it as history.

## Things that reference each other

Nothing checks these for you, so keep them consistent by hand:

- Service versions appear in `.devcontainer/compose.yaml`,
  `.github/workflows/rubyonrails.yml` and `docs/setup.md`, and all claim to match
  production. Changing one means changing the others.
- The four Sorbet-related pins in the `Gemfile` described above, which
  `docs/setup.md` also refers to (the `prism` workaround).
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
  managed from the separate `openaustralia/infrastructure` repository on GitLab
  (Ansible), which you probably
  cannot see from here. Treat the mechanism described in `docs/deployment.md` as history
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
