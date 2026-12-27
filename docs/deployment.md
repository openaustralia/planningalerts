# Deployment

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

## Sentry release tracking

Deploys automatically record a release and deploy in Sentry (org `oaf-org-au`, project `planning-alerts`) so issues can be tied to the deploy that introduced them. This runs via a Capistrano hook using the Sentry CLI on your machine (part of [#2049](https://github.com/openaustralia/planningalerts/issues/2049)).

The hook supports the v3 CLI (binary `sentry-cli`) and the newer v4 (binary `sentry`), preferring v4 when both are installed and logged in. `make setup` warns if neither is ready.

One-time setup per deployer machine, with v3, which is known to work end to end:

1. Install it from <https://docs.sentry.io/cli/installation/>
2. Log in from outside this repo: `cd ~ && sentry-cli login`. Inside the repo, the `url` in `.sentryclirc` sends the login to the wrong place ([infrastructure#880](https://gitlab.com/openaustralia/infrastructure/-/work_items/880)).
3. Verify: `sentry-cli info` should show the `oaf-org-au` organisation. It also warns that it's using `https://sentry.io` rather than the url in `.sentryclirc`, which is expected.

v4 has the same login problem, so log in with `cd ~ && sentry auth`, and check with `sentry auth status` rather than `sentry info`, which exits non-zero even when your login is fine ([#2183](https://github.com/openaustralia/planningalerts/issues/2183)). With a v4 browser login, creating the release has been refused with 403 Forbidden, which is still being looked into in infrastructure#880.

The repo's committed `.sentryclirc` holds the org and project. Both CLIs read it, and the deploy hook also reads the values out of it and passes them on the command line, so the one committed file stays authoritative.

Credentials are separate from that file and must never be committed. v3 keeps your token in `~/.sentryclirc` in your home directory; v4 keeps its login in `~/.config/sentry/cli.db`.

If the Sentry CLI is missing or unauthenticated the deploy still succeeds - the hook prints a warning and skips recording the release, so set it up before your next production deploy.

## whatismyip trust-boundary check

`GET /whatismyip` reports the IP Rails sees for the request, to aid checking Cloudflare/ALB proxying with a one-line curl rather than a real sign-in or a log dig. It returns the IP, or the IP plus ` FAIL` if that IP falls within Cloudflare's own published ranges, a sign the trust boundary isn't rewriting it to the real visitor IP. If Cloudflare's published ranges can't be fetched or look implausibly short, it returns the IP plus ` UNABLE TO CHECK` rather than risk reporting a false pass.

Off by default; turn it on for a server with the `provide_whatismyip` Flipper feature flag.

```sh
curl https://www.planningalerts.org.au/whatismyip
```

## Signup IP addresses

We record the IP address of the request that creates an alert or an account, in `alerts.signup_ip` and `users.signup_ip`, so we can spot several signups coming from the same place when we're looking at spam or abuse. They show on the alert and user pages in the admin backend, and the admin search box matches on them. `ExpireSignupIpsJob` clears anything older than 90 days, daily. See [doc/data_retention_policy.md](../doc/data_retention_policy.md).

This is only worth anything if `request.remote_ip` is the real visitor address rather than a proxy's, which is what the whatismyip check above is for.

## Password-protecting the idle environment

`www-idle.planningalerts.org.au` (the idle environment) uses HTTP basic auth so bots and casual visitors can't reach it. Further details including how to test included in `app/middleware/idle_basic_auth.rb`.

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
