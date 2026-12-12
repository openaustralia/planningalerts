# Getting a working environment

The short version lives in [`AGENTS.md`](../AGENTS.md): Docker Compose first, mise for Ruby. This page holds the
step-by-step detail.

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
while the tapioca pin (see "The version pins are one interlocking constraint" in `AGENTS.md`) holds it below 1.0, so this goes away
with [#2167](https://github.com/openaustralia/planningalerts/issues/2167).

## Seed data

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

## Platform and service versions

**Every service is pinned to `platform: linux/amd64`.** This is not incidental:
Sorbet has no `linux/arm64` build ([sorbet#4119](https://github.com/sorbet/sorbet/issues/4119)),
and neither does the PostGIS image. On Apple Silicon you must switch on "Use
Rosetta for x86/amd64 emulation on Apple Silicon" in Docker Desktop or the
containers will not start. Do not "helpfully" remove those `platform` keys.

Service versions in `.devcontainer/compose.yaml` deliberately match production:
PostGIS 15-3.4, Redis 6.2.6, Elasticsearch 7.17.7. Keep them matched when you
change one.

## Developing or testing on multiple worktrees in parallel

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
