# frozen_string_literal: true

require "spec_helper"

describe "API developer documentation for the authorities API" do
  include Devise::Test::IntegrationHelpers

  let(:admin) { create(:confirmed_user).tap { |user| user.add_role(:admin) } }

  before do
    Flipper.enable_group(:authorities_api, :admins)
    Flipper.enable_group(:authorities_api_stats, :admins)
  end

  it "documents the authorities list and its extra params for an admin" do
    sign_in admin

    get api_developer_path

    expect(response.body).to include("List of authorities")
    expect(response.body).to include("has_boundary")
    expect(response.body).to include("last_log_lines")
  end

  it "leaves out the extra params for someone with only authorities_api" do
    Flipper.disable(:authorities_api_stats)
    sign_in admin

    get api_developer_path

    expect(response.body).to include("List of authorities")
    expect(response.body).not_to include("last_log_lines")
  end

  it "leaves the authorities list out for someone without authorities_api" do
    sign_in create(:confirmed_user)

    get api_developer_path

    expect(response.body).not_to include("List of authorities")
  end

  it "leaves the authorities list out for someone not signed in" do
    get api_developer_path

    expect(response.body).not_to include("List of authorities")
  end

  describe "uncovered alerts" do
    before { Flipper.enable_group(:authorities_api_uncovered_alerts, :admins) }

    it "documents it for someone with authorities_api_uncovered_alerts, with an example on the API hostname" do
      key = create(:api_key, user: admin)
      sign_in admin

      get api_developer_path

      expect(response.body).to include("Alerts not covered by an authority")
      expect(response.body).to include("href=\"http://api.planningalerts.org.au/authorities/uncovered_alerts.json?key=#{key.value}\"")
    end

    it "leaves it out for someone without authorities_api_uncovered_alerts" do
      sign_in create(:confirmed_user)

      get api_developer_path

      expect(response.body).not_to include("Alerts not covered by an authority")
    end
  end
end
