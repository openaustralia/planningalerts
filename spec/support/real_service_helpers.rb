# frozen_string_literal: true

# For the specs in spec/integration, which talk to the real Elasticsearch and
# Redis that production uses, because the rest of the suite stubs them out.
module RealServiceHelpers
  # Only failing to connect counts as the service not running. Anything else,
  # such as WebMock blocking the request, still fails the example.
  CONNECTION_ERRORS = [Faraday::ConnectionFailed, Redis::BaseConnectionError].freeze

  # Skips the example, with a message, when the block can't connect to the
  # service, as when running Rails on the host (#2293). On CI the service must
  # be there, so the error is raised instead and the example fails.
  def skip_unless_reachable(service)
    yield
  rescue *CONNECTION_ERRORS => e
    raise if ENV["CI"].present?

    skip "#{service} isn't reachable (#{e.class}: #{e.message}). `make test` starts it"
  end

  # Lets HTTP requests to the given URL's host through to the real server,
  # rather than VCR or WebMock. Requests to any other host are still blocked.
  def with_real_http(url, &block)
    VCR.turned_off(ignore_cassettes: true) do
      WebMock.disable_net_connect!(allow: URI(url).host)
      block.call
    ensure
      # Back to WebMock's default, which nothing in spec_helper.rb changes
      WebMock.disable_net_connect!
    end
  end
end
