# frozen_string_literal: true

source "https://rubygems.org"

ruby file: ".ruby-version"

# Gems that have been bundled with ruby but must now be explicitly listed to be available
gem "net-imap"

gem "bootsnap", require: false
gem "rails", "~> 8.0.5"
gem "rake"

# TODO: #2167 Remove this pin once tapioca's incompatibility with zeitwerk >= 2.7
# is fixed upstream (or we drop tapioca/sorbet entirely)
# tapioca 0.15.1 crashes on zeitwerk >= 2.7 (Zeitwerk::Registry.loaders no
# longer responds to flat_map). tapioca 0.16-0.19 work with zeitwerk 2.8.2
# but hit a separate require-hooks double-load bug instead. 0.15.1 +
# zeitwerk ~2.6 is the only combination that's fully clean.
gem "zeitwerk", "~> 2.6.0"

gem "pg"

# Supports postgis so we can magically do spatial queries
gem "activerecord-postgis-adapter", "~> 11.0.0" # 11.1+ needs Rails 8.1

# API
gem "dalli"

# For throttling API requests
gem "rack-attack"

# Admin interface
gem "administrate", "~> 1.0.0"

# Logging in and such things
gem "devise", "~> 5.0" # Pin to a particular major version to get deprecation warnings
gem "pundit", "~> 2.2"
gem "rolify"

# Extra validation
gem "validates_email_format_of"
gem "validate_url"

# Background queue uses sidekiq
gem "sidekiq", "~> 7.0"
# Run cron jobs alongside sidekiq. Only use this for jobs that need
# to run once across a cluster. We're still using "regular" cron
# for jobs that need to run on every machine
gem "sidekiq-cron"

# TODO: Remove once ActiveSupport::Cache::RedisCacheStore supports connection_pool
# 3.x's keyword-args-only API. Pinned because devise 5.0.4 transitively pulls in
# connection_pool 3.0.2, which breaks Rails boot via config/initializers/rack_attack.rb.
gem "connection_pool", "< 3"

# For accessing external urls
# TODO: #2167 Just pick one and use it for everything
gem "httparty", ">= 0.24.0" # fix CVE-2025-68696
gem "rest-client"

# Pagination
gem "kaminari"

# Geocoding and location stuff
gem "geokit"
# rexml is used by geokit but is no longer by default in ruby 3.1
gem "rexml"

# CSS related stuff
gem "autoprefixer-rails"
gem "tailwindcss-rails", "~> 2.0"

# Sanitizing and manipulating user input
gem "rails_autolink"
gem "sanitize"

# Startup setup and environment
gem "dotenv-rails"
gem "foreman"

# Figure out who is likely to be human
gem "recaptcha", require: "recaptcha/rails"
# Self-hosted proof-of-work alternative to a captcha. See doc/altcha.md
gem "altcha"

# Site search
gem "searchkick"

# Used to parse different external application feeds
gem "nokogiri", ">= 1.19.4" # fix GHSA-5prr-v3j2-97mh (no CVE assigned)

# Speed up json parsing
# TODO: #2167 Double check where this is being used
gem "oj"

# For logging API calls to elasticsearch
# We can't upgrade elasticsearch gem until we've upgraded the server
# TODO: #2167 Fix this
gem "elasticsearch", "~> 7"
# Elasticsearch doesn't seem to include this dependency even though it's necessary
# with faraday 2 which is needed by the gem. Weird.
gem "faraday-net_http_persistent"

# For conditional counter caches (used to count visible comments)
gem "counter_culture"

# Make it easier for people using the API by setting CORS headers
gem "rack-cors"

# For type checking
# TODO: #2167 Remove this pin once tapioca's require-hooks double-load bug is fixed upstream (`bin/tapioca dsl` fails with double sig load).
gem "sorbet-runtime", "< 0.6"

# For automatic creation of github issues when scrapers are broken
gem "octokit"
# Just including faraday-multipart and faraday-retry to keep octokit quiet
gem "faraday-multipart"
gem "faraday-retry"
# For authenticating to github as a GitHub App. Octokit doesn't generate the JWTs itself
gem "jwt"

# For rendering json output
gem "jb"

# For sending notifications to Slack about bounced emails to authorities
gem "slack-notifier"

# Provide a url endpoint that checks the health of the app
# (used by load balancer)
gem "health_check"

# For accessing the Github GraphQL API which we're using for accessing projects
# which we're using for managing the list of broken scrapers
gem "graphql-client"

# For feature flags
gem "flipper"
gem "flipper-redis"
gem "flipper-ui"

# Testing this out for application performance monitoring
gem "skylight"

# For making more reusable and testable components
gem "view_component"

# For uploading sitemaps to S3 and uploading attachments to S3 using active storage
gem "aws-sdk-s3"

# For generating sitemaps for search engines
gem "sitemap_generator"

# For accessing wikidata
gem "sparql-client"
gem "wikidata"

# For reading in authority boundary data
gem "rgeo-shapefile"
gem "rubyzip"

# Using this webserver for development and production
gem "puma"

# Locking sprockets version
gem "sprockets"
# Provides config.assets. It used to come in through sassc-rails, which
# administrate 1.0 no longer depends on.
gem "sprockets-rails"

# Needed for getting boundary data into maps
gem "rgeo-geojson"

# For compressing javascript
gem "terser"

# For versioning changes in the admin panel
# Using forked version so we can get access to
# https://github.com/IrvanFza/administrate-field-paper_trail/pull/1/files
# TODO: #2167 Move to upstream once this gets merged
gem "administrate-field-paper_trail", github: "DaanVanVugt/administrate-field-paper_trail",
                                      branch: "feature/link-to-whodunnit"
gem "paper_trail"

# A/B testing
gem "split", require: "split/dashboard"

# For some reason this now needs to be available in development (as well as test) for the mailer previews to work
gem "rspec-rails"

# For proxying requests to plausible.io analytics
gem "rack-proxy"

group :test do
  gem "capybara"
  gem "email_spec"
  gem "factory_bot"
  gem "factory_bot_rails"
  gem "rails-controller-testing"
  gem "selenium-webdriver", ">= 4.14.0" # fix CVE-2023-5590 and provides Selenium Manager which replaces unmaintained webdrivers gem
  gem "simplecov", require: false
  gem "timecop"
  gem "vcr"
  gem "webmock"
  # FIXME: #2166 stop using `mock_model` and remove this
  gem "rspec-activemodel-mocks"
  # For automated accessibility testing
  gem "axe-core-capybara"
  gem "axe-core-rspec"
  # For visual differencing using percy.io
  gem "percy-capybara"
end

group :development do
  # Lists each model's columns, indexes and foreign keys in a comment at the top of the model
  gem "annotaterb"

  # To profile code in development
  gem "rack-mini-profiler"

  # For static type checking
  # TODO: #2167 Remove this pin once tapioca's require-hooks double-load bug is fixed upstream (`bin/tapioca dsl` fails with double sig load).
  gem "sorbet", "< 6.0"
  gem "spoom"
  # TODO: #2167 Remove this pin once tapioca's require-hooks double-load bug is fixed upstream (`bin/tapioca dsl` fails with double sig load).
  # This pin also holds prism at 0.30.0 (rbi requires prism < 1.0), which fails to build with
  # GCC 15 (for example Ubuntu 26.04). mise.toml sets CFLAGS to work around it; without mise
  # run `CFLAGS=-Wno-error bundle install`. Fixed upstream in prism 1.x.
  gem "tapioca", "~> 0.15.1"

  # For guard and associated bits
  gem "growl"
  gem "guard"
  gem "guard-rspec"
  gem "guard-rubocop"
  gem "rb-fsevent"
  gem "rb-inotify", require: false

  gem "rails_live_reload"

  # For a better error page in development
  gem "better_errors"
  gem "binding_of_caller"

  # For deployment
  gem "bcrypt_pbkdf", "~> 1.1"
  gem "capistrano", require: false
  # For puma 6 support we're using the "beta" version
  gem "capistrano3-puma", ">= 6.0.0.beta.1", require: false
  gem "capistrano-aws", require: false
  gem "capistrano-bundler", require: false
  gem "capistrano-rails", require: false
  gem "capistrano-rvm", require: false
  gem "capistrano-tagging3", "~> 2.0", require: false
  gem "ed25519", "~> 1.3"

  # Help with code quality
  gem "brakeman"
  gem "erb_lint", require: false
  gem "rubocop", require: false
  gem "rubocop-capybara", require: false
  gem "rubocop-factory_bot", require: false
  gem "rubocop-rails", require: false
  gem "rubocop-rake", require: false
  gem "rubocop-rspec", require: false
  gem "rubocop-rspec_rails", require: false
  gem "rubocop-sorbet", require: false

  # To help identify database issues
  gem "active_record_doctor"

  # Local audit of Gemfile and ruby version
  gem "bundler-audit", require: false
  gem "ruby_audit", require: false
end

# Error tracking, tracing and profiling with Sentry, following the canonical
# configuration in the infrastructure repo's docs/monitoring.md
gem "sentry-rails"
gem "sentry-ruby"
gem "sentry-sidekiq"
# Profiler used by Sentry profiling (requires Ruby 3.2+)
gem "vernier"

group :production do
  # Javascript runtime (required for precompiling assets in production)
  gem "mini_racer"
  gem "uglifier"
  # TODO: Move to cloudflare-rails 7.x once we are on Rails 7.2+
  gem "cloudflare-rails", "~> 6.2.0"
end

# Not direct dependencies, but bundler-audit flags them;
# pinning here forces recent enough versions
gem "bcrypt", ">= 3.1.22" # fix CVE-2026-33306 (required by devise)
gem "msgpack", ">= 1.8.2" # fix CVE-2026-54522 (required by bootsnap)
gem "rails-html-sanitizer", ">= 1.7.1" # fix GHSA-cj75-f6xr-r4g7 (required by actionview)
gem "webrick", ">= 1.8.2" # fix CVE-2025-6442 (required by rackup)

# Fix WARN: Unresolved or ambiguous specs during Gem::Specification.reset
gem "erb", "~> 6.0"
gem "psych", "~> 5.1"
