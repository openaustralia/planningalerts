<p align="center">
  <a href="https://www.planningalerts.org.au"><img src="docs/images/readme-banner.png" width="100%" alt="Planning Alerts: find out what's being built and knocked down in your community"></a>
</p>

<h3 align="center">Find out and have your say about development applications in your area</h3>

<p align="center">This is the code for the <a href="https://www.planningalerts.org.au/">web application</a> side of things, written using Ruby on Rails.</p>

<p align="center">
  <a href="https://www.planningalerts.org.au"><b>Website</b></a> ·
  <a href="#getting-started">Getting started</a> ·
  <a href="#documentation">Documentation</a> ·
  <a href="https://www.planningalerts.org.au/how_to_write_a_scraper">Write a scraper</a> ·
  <a href="#contributing">Contributing</a> ·
  <a href="#support-our-work">Support our work</a>
</p>

<p align="center">
  <a href="https://github.com/openaustralia/planningalerts/actions/workflows/rubyonrails.yml"><img src="https://img.shields.io/github/actions/workflow/status/openaustralia/planningalerts/rubyonrails.yml?branch=main&amp;style=flat-square&amp;label=build" alt="Build status"></a>
  <a href="https://www.skylight.io/app/applications/JANyIYPM9FwR"><img src="https://badges.skylight.io/status/JANyIYPM9FwR.svg?token=dDtVtXbOqFPrEZjsGnMPoT-Ss9h3UHtYtZZjFLE9KWo" alt="View performance data on Skylight"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/licence-GPL--2.0-414860?style=flat-square" alt="Licence: GPL 2.0"></a>
  <a href="#contributing"><img src="https://img.shields.io/badge/contributions-welcome-03827a?style=flat-square" alt="Contributions welcome"></a>
</p>

## Introduction

You'd probably know if your next door neighbour was going to knock their house down (you'd get a letter through the door telling you they had applied for planning permission and asking you what you thought about it). But you'd probably never find out if the old cinema or pub 5 streets away is going to be converted into luxury flats until the bulldozers turned up.

Planning Alerts is a free independent Australian library service collecting information from as many planning authority websites as possible. The collection can be searched, and library members receive emails with details of applications near them. This service enables shared scrutiny of what is being built (and knocked down) in people's communities.

Planning Alerts is brought to you by the [OpenAustralia Foundation](https://www.oaf.org.au/). It was created by Matthew Landauer and Katherine Szuminska.

> [!TIP]
> To be able to cover the whole country we need help in writing web scrapers to search the websites of every planning authority. If you're interested in contributing a scraper, read our [step-by-step guide to writing scrapers](https://www.planningalerts.org.au/how_to_write_a_scraper) on our scraping platform, [morph.io](https://morph.io/).

## Getting started

### Install dependencies

* [Docker compose](https://docs.docker.com/compose/install/)

### Checkout the project

```bash
git clone https://github.com/openaustralia/planningalerts.git
cd planningalerts
```

### Start the application

```sh
make up       # builds, sets up the database on first run, then http://localhost:3000
make          # lists the other targets: status, logs, shell, down, clobber
```

Run the specs with `make test`. [Development](docs/development.md) covers everything else, including API keys, emails and test data.

<details>
<summary><a id="if-the-app-wont-start"></a><b>If the app won't start</b></summary>
<br>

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

</details>

<details>
<summary><a id="ports-and-multiple-worktrees"></a><b>Ports and multiple worktrees</b></summary>
<br>

To move a port, for example `WEB_PORT=3072` (30PA) so logins for different projects don't mix, or to run more than
one worktree at once, see [Developing or testing on multiple worktrees in parallel](docs/setup.md#developing-or-testing-on-multiple-worktrees-in-parallel).

</details>

<details>
<summary><a id="cleaning-up-and-other-ways-to-run-it"></a><b>Cleaning up, and other ways to run it</b></summary>
<br>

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

</details>

## Documentation

- <a id="development"></a>[Development](docs/development.md): <a id="accessing-the-api-in-development"></a>[Accessing the API in development](docs/development.md#accessing-the-api-in-development), <a id="sharing-your-development-server"></a>[Sharing your development server](docs/development.md#sharing-your-development-server), <a id="run-the-tests"></a>[Run the tests](docs/development.md#run-the-tests), <a id="setup-development-data"></a>[Setup development data](docs/development.md#setup-development-data), <a id="using-production-data-locally"></a>[Using production data locally](docs/development.md#using-production-data-locally), <a id="api-keys-in-development"></a>[API keys in development](docs/development.md#api-keys-in-development), <a id="getting-a-google-maps-key-quickly"></a>[Getting a Google Maps key quickly](docs/development.md#getting-a-google-maps-key-quickly), <a id="emails-in-development"></a>[Emails in development](docs/development.md#emails-in-development), <a id="testing-throttle-limits"></a>[Testing throttle limits](docs/development.md#testing-throttle-limits), <a id="type-checking"></a>[Type checking](docs/development.md#type-checking), <a id="other-useful-docker-commands"></a>[Other useful docker commands](docs/development.md#other-useful-docker-commands), <a id="if-things-go-wrong-with-gem-updates"></a>[If things go wrong with gem updates](docs/development.md#if-things-go-wrong-with-gem-updates), <a id="to-run-style-and-coding-checks"></a>[To run style and coding checks](docs/development.md#to-run-style-and-coding-checks), <a id="to-check-for-security-updates"></a>[To check for security updates](docs/development.md#to-check-for-security-updates)
- <a id="authorities"></a>[Authorities](docs/authorities.md): <a id="adding-a-new-authority"></a>[Adding a new authority](docs/authorities.md#adding-a-new-authority)
- <a id="deployment"></a>[Deployment](docs/deployment.md): <a id="sentry-release-tracking"></a>[Sentry release tracking](docs/deployment.md#sentry-release-tracking), <a id="whatismyip-trust-boundary-check"></a>[whatismyip trust-boundary check](docs/deployment.md#whatismyip-trust-boundary-check), <a id="signup-ip-addresses"></a>[Signup IP addresses](docs/deployment.md#signup-ip-addresses), <a id="password-protecting-the-idle-environment"></a>[Password-protecting the idle environment](docs/deployment.md#password-protecting-the-idle-environment), <a id="periodic-jobs"></a>[Periodic jobs](docs/deployment.md#periodic-jobs), <a id="utilities"></a>[Utilities](docs/deployment.md#utilities), <a id="upgrading-ruby-in-production"></a>[Upgrading Ruby in production](docs/deployment.md#upgrading-ruby-in-production), <a id="update-the-application-code"></a>[Update the application code](docs/deployment.md#update-the-application-code), <a id="upgrade-ruby-in-staging"></a>[Upgrade ruby in staging](docs/deployment.md#upgrade-ruby-in-staging), <a id="upgrade-ruby-in-production"></a>[Upgrade ruby in production](docs/deployment.md#upgrade-ruby-in-production), <a id="tidy-up"></a>[Tidy up](docs/deployment.md#tidy-up)
- [Setup](docs/setup.md): getting a working environment, step by step
- [Architecture](docs/architecture.md): how applications come in and alerts go out
- [Principles](doc/principles.md) and [visual design](doc/visual-design.md)
- [Manual testing](doc/manual-test-on-dev.md), [data retention](doc/data_retention_policy.md) and [ALTCHA](doc/altcha.md)
- [AGENTS.md](AGENTS.md): working knowledge of the codebase for AI coding agents, and a useful orientation for people too
- [Glossary](GLOSSARY.md)

## Contributing

* Fork the project on GitHub.
* Make a topic branch from the main branch.
* Make your changes and write tests.
* Commit the changes without making changes to any files that aren't related to your enhancement or fix.
* Send a pull request against the main branch.

This repository follows the OpenAustralia Foundation's [contributing guide](https://github.com/openaustralia/.github/blob/main/.github/CONTRIBUTING.md), which covers branches, pull requests, sign-off and how to disclose help from AI tools. Report a bug or suggest a feature in [GitHub issues](https://github.com/openaustralia/planningalerts/issues).

<a href="https://github.com/openaustralia/planningalerts/graphs/contributors"><img src="https://contrib.rocks/image?repo=openaustralia/planningalerts&amp;max=24&amp;columns=12" alt="People who have contributed to Planning Alerts"></a>

## Support our work

We're powered by donations from people like you. Your donations keep Planning Alerts running.

<a href="https://donate.planningalerts.org.au"><img src="https://img.shields.io/badge/Donate-800000?style=for-the-badge" alt="Donate"></a>
<a href="https://github.com/sponsors/openaustralia"><img src="https://img.shields.io/badge/Sponsor_on_GitHub-24292f?style=for-the-badge&amp;logo=githubsponsors" alt="Sponsor on GitHub"></a>

<sub>OpenAustralia Foundation is an online library and a charity registered with [ACNC](https://www.acnc.gov.au/charity/charities/6bf25724-39af-e811-a960-000d3ad24282/profile), endorsed for charity tax concessions. At this time, donations are **not** tax deductible.</sub>

## Credits

Our awesome contributors can be found on the [Planning Alerts site](https://www.planningalerts.org.au/about).

This project is tested with [BrowserStack](https://www.browserstack.com).

<a id="license"></a>

## Licence

GPLv2, see the [LICENSE](LICENSE) file for full details.
