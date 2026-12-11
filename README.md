# PlanningAlerts

![example workflow](https://github.com/openaustralia/planningalerts/actions/workflows/rubyonrails.yml/badge.svg)
[![View performance data on Skylight](https://badges.skylight.io/status/JANyIYPM9FwR.svg?token=dDtVtXbOqFPrEZjsGnMPoT-Ss9h3UHtYtZZjFLE9KWo)](https://www.skylight.io/app/applications/JANyIYPM9FwR)

Find out and have your say about development applications in your area.

This is the code for the [web application](https://www.planningalerts.org.au/) side of things written using Ruby on Rails.

If you're interested in contributing a scraper read our [step-by-step guide to writing scrapers](https://www.planningalerts.org.au/how_to_write_a_scraper) on our scraping platform, [morph.io](https://morph.io/).

PlanningAlerts is brought to you by the [OpenAustralia Foundation](https://www.oaf.org.au/). It was created by Matthew Landauer and Katherine Szuminska.

## Development

### Install Dependencies

* [Docker compose](https://docs.docker.com/compose/install/)

### Checkout The Project

```bash
git clone https://github.com/openaustralia/planningalerts.git
cd planningalerts
```

### Start the application

```sh
make up       # builds, sets up the database on first run, then http://localhost:3000
make          # lists the other targets: status, logs, shell, down, clobber
```

`make clean` forces a rebuild but keeps the databases, which is worth doing after switching branches or changing
dependencies. `make clean-data` also deletes this checkout's databases (and Elasticsearch and Redis data) and leaves
other projects alone, which is what to run when you've finished with a worktree. `make clobber` does that and then
prunes unused Docker images and build cache for every project on the machine.

Without make, `docker compose up --build` does the same as `make up`, and VS Code and other dev container tools open
the same stack.

If you've used Docker here before, `docker volume rm planningalerts_gem_cache` frees the space the old gem volume
used, and any `ports` block you added to `docker-compose.override.yml` can go, as `.env` now sets the ports.

To run Rails on the host instead, for example for single-step debugging in an IDE, install
[mise](https://mise.jdx.dev) (preferred) or rbenv, then run `make setup`. It starts everything except `web`, installs
the Ruby in `.ruby-version` and the gems, and prepares the database. Then set `DB_HOST=localhost` and `DB_PORT=15432`
(or your `POSTGRES_PORT`), by hand or in a `.envrc` for direnv. This doesn't fully work yet, as Rails can't reach
Redis or Elasticsearch from the host; see [#2293](https://github.com/openaustralia/planningalerts/issues/2293).

### Ports and multiple worktrees

To move a port, for example `WEB_PORT=3072` (30PA) so logins for different projects don't mix, or to run more than
one worktree at once, see [Developing or testing on multiple worktrees in parallel](AGENTS.md#developing-or-testing-on-multiple-worktrees-in-parallel) in AGENTS.md.

### If the app won't start

Startup fails loudly on purpose, so a broken setup gets noticed instead of hiding behind a container that looks fine.
If setup fails, the `web` container stops. If it takes longer than `START_LIMIT` (5 minutes here, set in
`.devcontainer/compose.yaml`), the container is marked unhealthy. Either way `make up` reports the failure, and the dev
container shows an error instead of opening.

To fix it:

1. `make status` shows which container stopped or is unhealthy, and `make logs SERVICE=web` shows why.
2. `make shell` opens a shell in a fresh `web` container even when it has stopped, so you can rerun the setup by hand
   and fix the problem.
3. `make up`, or reopen the dev container, to start again.

On a slow machine, a longer limit can go in `.env`, for example `START_LIMIT=20m`.

### Accessing the API in development

The `api` and `api-idle` hostnames only serve the API, as in production, and return a 404 for everything else.
Other hostnames, including `localhost`, return a 404 for API paths. Use these hostnames to get the same subdomains as
production:

| Development | Production |
| --- | --- |
| <http://api.pa.org.localhost:3000> | `api.planningalerts.org.au` |
| <http://api-idle.pa.org.localhost:3000> | `api-idle.planningalerts.org.au` |
| <http://www.pa.org.localhost:3000> or <http://localhost:3000> | `www.planningalerts.org.au` |

For example, `curl http://api.pa.org.localhost:3000/authorities.json?key=your-api-key`. The examples on
<http://localhost:3000/api/developer> already use the development API hostname. If you've set `WEB_PORT` in `.env`,
use that port instead of 3000.

Chrome, Firefox and curl send `*.localhost` names to your own machine. If something else can't find them (Safari,
for example), add them to `/etc/hosts`:

```
127.0.0.1 api.pa.org.localhost api-idle.pa.org.localhost www.pa.org.localhost
```

### Sharing your development server

To open your development server from a phone or another machine, through a tunnel such as
[ngrok](https://ngrok.com/), list its hostname in `DEV_EXTRA_HOSTS` in `.env`, then restart with `make down && make up`.
A leading dot allows every subdomain, which suits tunnels that change name each time, and commas separate several:

```
DEV_EXTRA_HOSTS=.ngrok-free.dev
```

Without it, Rails shows a "Blocked hosts" page. Anyone who finds the tunnel's address can reach your server, so before
you share it remember that they can sign in with the seeded `admin@example.com` login, see full error pages, and see
any production data you have loaded. Stop the tunnel when you're done.

To serve the API through a tunnel, give it a second hostname and list that in `DEV_API_HOSTS`, which also allows it.
It then behaves like the [API hostnames](#accessing-the-api-in-development), serving the API and nothing else:

```
DEV_API_HOSTS=yourname-api.ngrok-free.dev
```
and then run the ngrok command, for example:
```
ngrok http --url yourname-api.ngrok-free.dev 3072
```

Over a tunnel, links in emails still point at `localhost`.


### Run The Tests

`make test`, `make lint` and `make typecheck` run the same checks as CI. `make test ARGS=spec/models/alert_spec.rb`
runs just one file. To rerun the affected tests as you work:

* In a separate window - `docker compose run web bin/guard`
* Press enter to run all the tests

### Setup Development Data

Initially `db/seeds.rb` (run by `bin/setup` on the first `make up`) will have set up:

* user `admin@example.com`
    * confirm via the email at http://localhost:1080/
    * Add the admin role using the rails console command `User.find_by(email: "admin@example.com").add_role(:admin)`
* user `jane@example.com`, a normal person (confirm via the same email inbox), with
    * an alert at Marrickville Town Hall, covered by Marrickville's boundary
    * an alert near Gundagai that no authority covers, shown on the "Alerts not covered by an authority" admin page
* Authority: Logan City Council, with no boundary, and
    * Application for a building format plan (1 into 2 lots) at 69 Fedrick Street, Boronia Heights QLD 4124
* Authority: Marrickville Council, with a rough boundary, and
    * Application to demolish a swimming pool at 28 Grey Street, Emu Plains NSW 2750
* the authorities API flags turned on for admins, so their API documentation and calls work once you have the admin role

Running the seeds again (`bin/rails db:seed`) adds anything missing and leaves existing records alone. They refuse to
run in production.

Note: external links to morph.io and the council site for the Marrickville example are broken as the external site details
have changed in the last 5+ years. The Logan scraper still works, so use that authority for manual checks.

#### Using production data locally

If you want to use production data locally, follow the instructions in the [doc/using_production_data_locally.md](doc/using_production_data_locally.md) file.

### API keys in development

Maps, address lookups and importing applications need keys that aren't committed. In production they come from the
encrypted Rails credentials. In development they come from environment variables, which you put in your gitignored `.env`
(copy `.env.example`, which lists the names):

* `GOOGLE_MAPS_API_KEY`, `GOOGLE_MAPS_SERVER_KEY`, `GOOGLE_MAPS_EMAIL_KEY` and `GOOGLE_MAPS_CRYPTOGRAPHIC_KEY`: use
  restricted development keys, not the production ones. Without them maps don't show and an address can't be looked up,
  so searching by address and adding an alert fail.
* `MORPH_API_KEY`: your own key from your account on [morph.io](https://morph.io); see the
  [morph.io API documentation](https://morph.io/documentation/api). Without it the "Import applications" button in the
  admin is refused with a message saying so.

#### Getting a Google Maps key quickly

Google's free [Maps Demo Key](https://mapsplatform.google.com/maps-demo-key/) needs only a personal Google account (a
Google Workspace account isn't eligible) and no credit card. Put the same key in `GOOGLE_MAPS_API_KEY` and
`GOOGLE_MAPS_SERVER_KEY`. Google says it covers the Maps JavaScript API and the Geocoding API, so the map script, address
search and alert sign-up should work. It is for testing only and has a daily limit, after which it pauses until the next
day with no charge ([docs](https://developers.google.com/maps/demo-key)).

It is not listed as covering the Static Maps and Street View Static APIs, which draw the map and street view images
on application pages and in emails (`GOOGLE_MAPS_EMAIL_KEY`). It also has no URL signing secret
(`GOOGLE_MAPS_CRYPTOGRAPHIC_KEY`). Those images need a standard key from a Google Cloud project with billing enabled.
Restrict that key to those APIs and set a budget cap on the project. Without them, the images show a Google error
picture and everything else still works.

If you restrict the browser key (`GOOGLE_MAPS_API_KEY`) by HTTP referrer, allow your local addresses, such as
`http://localhost:*/*` and `http://*.pa.org.localhost:*/*`. The web port differs between worktrees, hence the `*`. The
production keys are restricted to our own sites, so they don't work from these addresses: the address field then shows a
grey "!" icon and the browser console says the referrer isn't allowed. Don't loosen the production key to fix that. Use
a development key instead.

Restart the stack after changing `.env` (`make down` then `make up`). The app reads these as
`Rails.configuration.x.google_maps.*` and `Rails.configuration.x.morph_api_key`, set in `config/environments/`.

An import also tries to create or update a GitHub issue for a broken authority. Development has no GitHub credentials,
so it skips that step and logs a warning saying what it would have done.

### Emails in development

In development all emails are sent locally to [mailcatcher](https://mailcatcher.me/). The emails can be viewed at <http://localhost:1080>.

Email templates are developed using [Maizzle](https://maizzle.com/). The development workflow goes as follows:

```sh
cd maizzle
npm run dev production
```

Then point your browser at <http://localhost:3000/rails/mailers/>. As you edit the templates in `maizzle/src/templates`, the templates will
get automatically compiled to the erb template in the main rails app tree and will also refresh the browser.

### Testing throttle limits

Rack::Attack's per-IP request limits (`config/initializers/rack_attack.rb`) are normally too high to trip by hand. Set `THROTTLE_DIVISOR` to divide every limit by that number, so a handful of requests is enough to see a `429`:

```sh
THROTTLE_DIVISOR=5 docker compose up
```

Defaults to `1` (no change), so ordinary development work isn't affected unless you opt in.

### Type checking

We're using [Sorbet](https://sorbet.org/) to add type checking to Ruby which otherwise is a dynamic language. To run the type checker:

```sh
docker compose run web bin/srb
```

To update the rbi files, use these commands:
```sh
docker compose run web bin/tapioca gem
docker compose run web bin/tapioca dsl
docker compose run web bin/tapioca dsl --environment=test
```

Or run `make generate-rbi`, which runs all three in the order that works (the last with `CI=true`, as CI does).

We use Shopify's [tapioca](https://github.com/Shopify/tapioca) gem to manage all our rbi files. We **don't** use `bundle exec srb rbi ...`.

### Other useful docker commands

* `docker compose ps` - View running containers and their status
* `docker compose logs [-f] [service]` - View logs for all or a specific service, add `-f` to continue watching (the up command also does this)
* `docker compose restart web` - Restart the web container (eg when you make a change to the code)
* `docker compose down` - Stop and remove containers (keeps volumes and images intact for quick restart)
* `docker compose exec web bash` - Run a shell in the running container
* `docker compose run --rm web bin/rails console` - Run a once-off command in new container and then clean it up afterwards
* `docker system prune --all` - Remove all stopped containers, orphaned images / networks, build cache etc. (Remove the -v if you want to keep your databases and gem cache)

#### If things go wrong with gem updates

If things go wrong, force a rebuild from scratch (preserving DB volumes):
```shell
make clean
make up
```
Then rebuild sorbet again in another terminal window:
```shell
docker compose run web bin/srb
docker compose run web bin/tapioca gem
docker compose run web bin/tapioca dsl
docker compose run web bin/tapioca dsl --environment=test
```

## Deployment

The code is deployed using Capistrano. To deploy to production run:

```sh
bundle exec cap production deploy
```

This command is defined in `config/deploy.rb`.

Production is blue/green: of the two environments, the active one takes traffic for `www.` and the idle one for
`www-idle.`. Pick the environment with `BLUE_GREEN`, either `blue` or `green`, or `active` or `idle` to use whichever
one the load balancer currently sends that traffic to:

```sh
BLUE_GREEN=idle bundle exec cap production deploy
```

Each deploy is tagged in git with the stage and environment, for example `production_green_20260927010203`.

Sometimes you want to deploy an alternate branch, for instance when deploying to the `test` stage.
In this case you'll need to set the `branch` variable after recipes are loaded by using the `--set` argument instead of `--set-before`, e.g.

```sh
bundle exec cap staging --set branch=a-branch-i-want-to-test deploy
```

View more available Capistrano commands with:

```sh
bundle exec cap --tasks
```

### Sentry release tracking

Deploys automatically record a release and deploy in Sentry (org `oaf-org-au`, project `planning-alerts`) so issues can be tied to the deploy that introduced them. This runs via a Capistrano hook using the Sentry CLI on your machine (part of [#2049](https://github.com/openaustralia/planningalerts/issues/2049)).

The hook supports the v3 CLI (binary `sentry-cli`) and the newer v4 (binary `sentry`), preferring v4 when both are installed and logged in. `make setup` warns if neither is ready.

One-time setup per deployer machine, with v3, which is known to work end to end:

1. Install it from <https://docs.sentry.io/cli/installation/>
2. Log in from outside this repo: `cd ~ && sentry-cli login`. Inside the repo, the `url` in `.sentryclirc` sends the login to the wrong place ([infrastructure#880](https://gitlab.com/openaustralia/infrastructure/-/work_items/880)).
3. Verify: `sentry-cli info` should show the `oaf-org-au` organisation. It also warns that it's using `https://sentry.io` rather than the url in `.sentryclirc`, which is expected.

v4 has the same login problem, so log in with `cd ~ && sentry auth`, and check with `sentry auth status` rather than `sentry info`, which exits non-zero even when your login is fine ([#2183](https://github.com/openaustralia/planningalerts/issues/2183)). With a v4 browser login, creating the release has been refused with 403 Forbidden, which is still being looked into in infrastructure#880.

The repo's committed `.sentryclirc` holds the org and project. Both CLIs read it, and the deploy hook also reads the values out of it and passes them on the command line, so the one committed file stays authoritative.

Credentials are separate from that file and must never be committed. v3 keeps your token in `~/.sentryclirc` in your home directory; v4 keeps its login in `~/.config/sentry/cli.db`.

If the Sentry CLI is missing or unauthenticated the deploy still succeeds — the hook prints a warning and skips recording the release, so set it up before your next production deploy.

### whatismyip trust-boundary check

`GET /whatismyip` reports the IP Rails sees for the request, to aid checking Cloudflare/ALB proxying with a one-line curl rather than a real sign-in or a log dig. It returns the IP, or the IP plus ` FAIL` if that IP falls within Cloudflare's own published ranges, a sign the trust boundary isn't rewriting it to the real visitor IP. If Cloudflare's published ranges can't be fetched or look implausibly short, it returns the IP plus ` UNABLE TO CHECK` rather than risk reporting a false pass.

Off by default; turn it on for a server with the `provide_whatismyip` Flipper feature flag.

```sh
curl https://www.planningalerts.org.au/whatismyip
```

### Signup IP addresses

We record the IP address of the request that creates an alert or an account, in `alerts.signup_ip` and `users.signup_ip`, so we can spot several signups coming from the same place when we're looking at spam or abuse. They show on the alert and user pages in the admin backend, and the admin search box matches on them. `ExpireSignupIpsJob` clears anything older than 90 days, daily. See [doc/data_retention_policy.md](doc/data_retention_policy.md).

This is only worth anything if `request.remote_ip` is the real visitor address rather than a proxy's, which is what the whatismyip check above is for.

### Password-protecting the idle environment

`www-idle.planningalerts.org.au` (the idle environment) uses HTTP basic auth so bots and casual visitors can't reach it. Further details including how to test included in `app/middleware/idle_basic_auth.rb`.

## Upgrading Ruby in production

Upgrading Ruby in production is an unbelievably painful process right now. I'm sorry. Let's make it simpler
but in the meantime:

TODO: #2167 This section is now out of date as we now have a blue/green deploy setup that allows us to build a new
      image with a new ruby version and deploy it side by side with the old version and switch over between them

Note for new deploy on new servers: Make sure you run "bundle exec cap production puma:install" first. Otherwise the "puma:reload"
capistrano task will fail

### Update the application code

* Change `.ruby-version`. Run tests to make sure nothing has broken.

### Upgrade ruby in staging

* In the `oaf/infrastructure` repo update `roles/internal/planningalerts/meta/main.yml` to add the new ruby version before the current one. The last listed one is the default. We don't yet want to change the default
* Install the new ruby on the server by running `ansible-playbook site.yml -l planningalerts`. Remember to set your python virtual environment if you're using that.
* Deploy new version of the application with upgraded `.ruby-version` to staging by running `bundle exec cap staging deploy`
* Login to each webserver in turn (as root user). Then, `cd /srv/www/staging/current; gem install bundler:1.17.3`
* Login to each webserver in turn (as deploy user). Then `cd /srv/www/staging/current; bundle install --gemfile Gemfile --path /srv/www/staging/shared/bundle --deployment --without development test`. This step is necessary if you're upgrading a ruby major version. You might be able to skip it if not.
* Edit `roles/internal/planningalerts/templates/default` to change the ruby version used by passenger for staging
in staging to the new version
* Run ansible again with `ansible-playbook site.yml -l planningalerts`
* Check deployed staging is still working by going <https://www.test.planningalerts.org.au>

### Upgrade ruby in production

* Deploy new version of the application with upgraded `.ruby-version` to production by running `bundle exec cap production deploy`
* Check deployed production is still working by going <https://www.planningalerts.org.au>
* Login to each webserver in turn (as deploy user). Then `cd /srv/www/production/current; bundle install --gemfile Gemfile --path /srv/www/production/shared/bundle --deployment --without development test`. This step is necessary if you're upgrading a ruby major version. You might be able to skip it if not.
* Edit `roles/internal/planningalerts/templates/default` to change the ruby version used by passenger for production
in staging to the new version
* Run ansible again with `ansible-playbook site.yml -l planningalerts`
* Check deployed production is still working by going <https://www.planningalerts.org.au>

During this keep a close eye on disk space on the root partition as this might get close to full

### Tidy up

* Remove old ruby version from `roles/internal/planningalerts/meta/main.yml` in the `oaf/infrastructure` repo
* Rerun ansible with `ansible-playbook site.yml -l planningalerts`
* If you did a ruby major version upgrade (e.g. ruby 2.6.6 to 2.7.4) then you should also clean up an old unused bundler directory that is taking up a lot of space. Login to each webserver in turn (as deploy user). Then `cd /srv/www/staging/shared/bundle/ruby` and remove the unused directory (e.g. `2.6.0`). Do the same for production `cd /srv/www/production/shared/bundle/ruby`.

### Adding a new authority

Someone has just written a new scraper for PlanningAlerts, woohoo! :tada: Now we need to add it to the site.

The first step is to fork their repository into the @planningalerts-scrapers organisation. This gives us control over the repository. If we didn't do that then the person could potentially inject bad data without us noticing. A more likely problem is that they go off and do something else and we have no control of the repository to fix things.

Once you've done that add it to morph and do an initial scrape to get some data. It's always a good idea to check that the scraper is getting the data we expect. Just like you'd do if someone had fixed a scraper and opened a pull request.

Speaking of pull requests, because we've forked the scraper GitHub turns off issues on forked repositories. It's a good idea to switch it back on for ours so that other people can open issues and pull requests against the @planningalerts-scrapers repository.

Now that we have a working scraper and some data we can add the new authority to PlanningAlerts. First, log into the admin backend and browse to the authorities section:

<https://www.planningalerts.org.au/admin/authorities>

Click _New Authority_ in the top-right of the page. Now fill out all the details, here's what needs to go in each field:

* Full name: The full name of the authority that's displayed throughout the site, e.g. Bellingen Shire Council
* Short name: Used in the URL (must be unique), e.g. bellingen
* Email: email address that comments get sent to. Try and find a specific DA comment address or failing that use the main contact email address for the council, e.g. <da_comments@bellingen.nsw.gov.au>
* Scraping, morph name: The morph name of the scraper you just forked, e.g. planningalerts-scrapers/bellingen

Click _Create Authority_. Now scrape some applications so you can see them on the new authority page - click _Scrape_.

Visit the new authority page, e.g. <https://www.planningalerts.org.au/authorities/bellingen/>

You should see that some applications have already been collected. If not wait a few seconds and refresh the page. Once you've got some do a quick check on a few by clicking _Browse all recent applications_ and selecting a few. Make sure the comment form is visible (that means you set an email address).

If all looks good then thank the contributor for helping tens of thousands of people get PlanningAlerts by tweeting about it from @PlanningAlerts. It's always fun to @mention the council too, sometimes we get a RT :grinning:

>We've just added @BellingenShire thanks to @LoveMyData. Another 12,886 people can now get PlanningAlerts! e.g. <https://www.planningalerts.org.au/applications/898071>

## Periodic jobs

We use `sidekiq-cron` gem to run system-wide periodic jobs that are not tied to a specific server.
As noted in `Gemfile` Use "regular" cron for jobs that need to run on every machine (though none are
currently defined for the `deploy` user).

See `config/cron.yml` for the list of periodic jobs.

## Utilities

You can run rake tasks on the server using capistrano, for example:
```shell
bundle exec cap production rake:invoke TASK=my:rake_task
# Or with maintenance on before and off afterwards
bundle exec cap production rake:invoke:with_maintenance TASK=my:rake_task
```
Useful rake tasks:
* `db:version` - Retrieve the current schema version number
* `db:stats` - Show table count and size

Or you can run them locally, eg `bundle exec rake db:stats`

## Contributing

* Fork the project on GitHub.
* Make a topic branch from the main branch.
* Make your changes and write tests.
* Commit the changes without making changes to any files that aren't related to your enhancement or fix.
* Send a pull request against the main branch.

## To run style and coding checks

    bundle exec rubocop

## To check for security updates

Either check [Dependabot alerts](https://github.com/openaustralia/planningalerts/security/dependabot) 
for the main branch, taking note of when the last check was run, **or** run manually on current branch:

    bundle exec ruby-audit
    bundle exec bundle-audit

## Credits

Our awesome contributors can be found on the [PlanningAlerts site](https://www.planningalerts.org.au/about).

This project is tested with BrowserStack.

## License

GPLv2, see the LICENSE file for full details.
