# Architecture

The warnings an agent would otherwise get wrong are in [`AGENTS.md`](../AGENTS.md). This page holds the walkthrough
behind them.

## Data pipelines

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

## Conventions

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

## Front end

Views are ERB with Tailwind, and reusable markup goes in `app/components` as
ViewComponents. `doc/visual-design.md` holds the design intent and an inventory
of every user-facing page. `doc/principles.md` holds the product principles, and
"do less" at the top of that list is meant literally.

## Emails are generated

Email templates are authored in Maizzle under `maizzle/src/templates` and
compiled into the Rails tree. The generated files are listed in the `exclude`
block of `.erb_lint.yml`, which is the reliable way to tell which ones they are:

- `app/views/alert_mailer/alert.html.erb`
- `app/views/devise/mailer/confirmation_instructions.html.erb`
- `app/views/devise/mailer/reset_password_instructions.html.erb`
- `app/views/devise/mailer/unlock_instructions.html.erb`
- `app/views/users/activation_mailer/notify.html.erb`

To work on them, run `cd maizzle && npm run dev production` and preview at
<http://localhost:3000/rails/mailers/>. All development mail goes to mailcatcher
at <http://localhost:1080>.

## How email leaves the app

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
