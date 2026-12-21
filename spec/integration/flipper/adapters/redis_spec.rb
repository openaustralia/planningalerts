# frozen_string_literal: true

require "spec_helper"

# Feature flags through the Redis adapter production uses. The rest of the suite
# swaps in a PStore file adapter, so without this an upgrade to flipper,
# flipper-redis or redis could break every flag, including postal_smtp, which
# decides where all mail goes.
describe Flipper::Adapters::Redis do
  include RealServiceHelpers

  let(:redis) { Redis.new(url: Rails.configuration.x.flipper_redis_url) }
  let(:flipper) { Flipper.new(described_class.new(redis)) }
  let(:user) { create(:confirmed_user) }

  around do |example|
    skip_unless_reachable("Redis") { redis.ping }
    example.run
    flipper.remove(:integration_check)
  ensure
    redis.close
  end

  it "turns a flag on and off" do
    flipper.enable(:integration_check)
    expect(flipper.enabled?(:integration_check)).to be true

    flipper.disable(:integration_check)
    expect(flipper.enabled?(:integration_check)).to be false
  end

  it "turns a flag on for one person" do
    flipper.enable_actor(:integration_check, user)

    expect(flipper.enabled?(:integration_check, user)).to be true
    expect(flipper.enabled?(:integration_check, create(:confirmed_user))).to be false
  end
end
