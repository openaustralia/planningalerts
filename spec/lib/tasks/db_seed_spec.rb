# frozen_string_literal: true

require "spec_helper"

RSpec::Matchers.define_negated_matcher :not_change, :change

describe "db:seed", type: :task do
  # What db:seed runs
  def seed
    Rails.application.load_seed
  end

  def counts
    [User, Authority, Application, ApplicationVersion, Alert].index_with(&:count)
  end

  it "seeds development data, covering one alert and leaving the other uncovered" do
    seed

    expect(counts).to eq(User => 2, Authority => 2, Application => 2, ApplicationVersion => 2, Alert => 2)
    expect(Alert.where.not(authority_id: nil).count).to eq 1
    admin = User.find_by!(email: "admin@example.com")
    admin.add_role(:admin)
    expect(Flipper.enabled?(:authorities_api_uncovered_alerts, admin)).to be true
  end

  it "changes nothing when run again" do
    seed

    expect { seed }.not_to(change { counts })
  end

  it "leaves records that are already there alone" do
    create(:authority, short_name: "Logan", full_name: "Logan City Council", email: "someone@example.org")

    seed

    expect(Authority.find_by!(short_name: "Logan").email).to eq "someone@example.org"
  end

  it "refuses to run in production, before changing anything" do
    allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new("production"))

    expect { seed }.to raise_error(SystemExit).and(not_change { counts })
  end
end
