# Development

## Accessing the API in development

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

## Sharing your development server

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

## Run the tests

`make test`, `make lint` and `make typecheck` run the same checks as CI. `make test ARGS=spec/models/alert_spec.rb`
runs just one file. To rerun the affected tests as you work:

* In a separate window - `docker compose run web bin/guard`
* Press enter to run all the tests

## Setup development data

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

### Using production data locally

If you want to use production data locally, follow the instructions in the [doc/using_production_data_locally.md](../doc/using_production_data_locally.md) file.

## API keys in development

Maps, address lookups and importing applications need keys that aren't committed. In production they come from the
encrypted Rails credentials. In development they come from environment variables, which you put in your gitignored `.env`
(copy `.env.example`, which lists the names):

* `GOOGLE_MAPS_API_KEY`, `GOOGLE_MAPS_SERVER_KEY`, `GOOGLE_MAPS_EMAIL_KEY` and `GOOGLE_MAPS_CRYPTOGRAPHIC_KEY`: use
  restricted development keys, not the production ones. Without them maps don't show and an address can't be looked up,
  so searching by address and adding an alert fail.
* `MORPH_API_KEY`: your own key from your account on [morph.io](https://morph.io); see the
  [morph.io API documentation](https://morph.io/documentation/api). Without it the "Import applications" button in the
  admin is refused with a message saying so.

### Getting a Google Maps key quickly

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

## Emails in development

In development all emails are sent locally to [mailcatcher](https://mailcatcher.me/). The emails can be viewed at <http://localhost:1080>.

Email templates are developed using [Maizzle](https://maizzle.com/). The development workflow goes as follows:

```sh
cd maizzle
npm run dev production
```

Then point your browser at <http://localhost:3000/rails/mailers/>. As you edit the templates in `maizzle/src/templates`, the templates will
get automatically compiled to the erb template in the main rails app tree and will also refresh the browser.

## Testing throttle limits

Rack::Attack's per-IP request limits (`config/initializers/rack_attack.rb`) are normally too high to trip by hand. Set `THROTTLE_DIVISOR` to divide every limit by that number, so a handful of requests is enough to see a `429`:

```sh
THROTTLE_DIVISOR=5 docker compose up
```

Defaults to `1` (no change), so ordinary development work isn't affected unless you opt in.

## Type checking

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

## Other useful docker commands

* `docker compose ps` - View running containers and their status
* `docker compose logs [-f] [service]` - View logs for all or a specific service, add `-f` to continue watching (the up command also does this)
* `docker compose restart web` - Restart the web container (eg when you make a change to the code)
* `docker compose down` - Stop and remove containers (keeps volumes and images intact for quick restart)
* `docker compose exec web bash` - Run a shell in the running container
* `docker compose run --rm web bin/rails console` - Run a once-off command in new container and then clean it up afterwards
* `docker system prune --all` - Remove all stopped containers, orphaned images / networks, build cache etc. (Remove the -v if you want to keep your databases and gem cache)

### If things go wrong with gem updates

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

## To run style and coding checks

    bundle exec rubocop

## To check for security updates

Either check [Dependabot alerts](https://github.com/openaustralia/planningalerts/security/dependabot)
for the main branch, taking note of when the last check was run, **or** run manually on current branch:

    bundle exec ruby-audit
    bundle exec bundle-audit
